import ActivityKit
import OSLog
import SwiftUI

private struct WorkoutActivitySnapshot: Equatable {
    let attributes: WorkoutActivityAttributes
    let content: WorkoutActivityAttributes.ContentState
}

/// Keep one local Live Activity per workout. System timer views render elapsed time
/// directly from timestamps while the app is suspended.
struct WorkoutLiveActivitySync: ViewModifier {
    @ObservedObject var store: WorkoutStore
    let language: String
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var coordinator = WorkoutActivityCoordinator()

    init(store: WorkoutStore, language: String) {
        self.store = store
        self.language = language
    }

    private var snapshot: WorkoutActivitySnapshot? {
        guard let session = store.active else { return nil }
        let exercise = session.currentExercise
        let set = exercise?.currentSet
        let phase: WorkoutActivityAttributes.ContentState.Phase
        let phaseStart: Date
        switch set?.status {
        case .resting:
            phase = .resting
            phaseStart = set?.completedAt ?? session.startedAt
        case .lifting:
            phase = .lifting
            phaseStart = set?.startedAt ?? session.startedAt
        default:
            phase = .workout
            phaseStart = session.startedAt
        }
        return WorkoutActivitySnapshot(
            attributes: .init(sessionID: session.id, sessionStartedAt: session.startedAt),
            content: .init(phase: phase, phaseStartedAt: phaseStart,
                           exerciseName: exercise.flatMap { store.definition(id: $0.exerciseID)?.name(language: language) },
                           language: language))
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: snapshot, initial: true) { _, desired in
                coordinator.synchronize(desired)
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active { coordinator.synchronize(snapshot) }
            }
    }
}

@MainActor
private final class WorkoutActivityCoordinator: ObservableObject {
    private typealias LiveWorkout = Activity<WorkoutActivityAttributes>
    private var desired: WorkoutActivitySnapshot?
    private var isSynchronizing = false
    private var needsUpdate = false
    private var requestedSession: UUID?
    private let log = Logger(subsystem: "com.bosn.BoFit", category: "LiveActivity")

    func synchronize(_ snapshot: WorkoutActivitySnapshot?) {
        desired = snapshot
        needsUpdate = true
        guard !isSynchronizing else { return }
        isSynchronizing = true
        Task {
            while needsUpdate {
                needsUpdate = false
                await apply(desired)
            }
            isSynchronizing = false
        }
    }

    private func apply(_ snapshot: WorkoutActivitySnapshot?) async {
        let enabled = ActivityAuthorizationInfo().areActivitiesEnabled
        let sessionID = enabled ? snapshot?.attributes.sessionID : nil
        let activities = LiveWorkout.activities
        let existing = activities.first { $0.attributes.sessionID == sessionID }
        for activity in activities where activity.id != existing?.id {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        guard let sessionID, let snapshot, desired == snapshot else {
            if sessionID == nil { requestedSession = nil }
            return
        }
        let content = ActivityContent(state: snapshot.content, staleDate: nil)
        if let existing {
            requestedSession = sessionID
            if existing.content.state != snapshot.content { await existing.update(content) }
        } else if requestedSession != sessionID {
            do {
                _ = try LiveWorkout.request(attributes: snapshot.attributes, content: content, pushType: nil)
                requestedSession = sessionID
            } catch {
                log.info("Live Activity unavailable: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
