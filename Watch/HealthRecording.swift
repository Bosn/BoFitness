import HealthKit
import SwiftUI
import WatchKit

final class WatchDelegate: NSObject, WKApplicationDelegate {
    func handleActiveWorkoutRecovery() {
        Task { @MainActor in await HealthRecording.shared.recover() }
    }
}

/// One optional HealthKit workout per BoFit workout, including rests and exercise changes.
/// Sensor readings live only in memory and HealthKit, never in the Watch Connectivity replica.
@MainActor
final class HealthRecording: NSObject, ObservableObject {
    static let shared = HealthRecording()
    private let health = HKHealthStore()
    private let heart = HKQuantityType(.heartRate)
    private let energy = HKQuantityType(.activeEnergyBurned)
    private let recoveryKey = "healthWorkoutID"
    private var session: HKWorkoutSession?
    // Recovery can precede loading the replica. An unknown state is not a finish.
    private var workout: WristWorkout?
    private var owner: UUID?
    private var discard = false
    private var finalizing = false

    enum Phase { case idle, starting, recording, saving }
    @Published private(set) var phase = Phase.idle
    @Published private(set) var message: String?
    @Published private(set) var bpm: Int?
    @Published private(set) var kcal: Int?

    func update(_ current: WristWorkout) {
        workout = current
        guard let owner, let session, phase == .recording else { return }
        let action = current.recordingAction(for: owner)
        guard action != .keep else { return }
        discard = action == .discard
        phase = .saving
        session.stopActivity(with: .now)
    }

    func start(for id: UUID) async {
        guard phase == .idle, workout?.sessionID == id else { return }
        message = nil
        phase = .starting
        do {
            guard HKHealthStore.isHealthDataAvailable() else { return failedStart() }
            let type = HKWorkoutType.workoutType()
            try await health.requestAuthorization(toShare: [type, energy], read: [heart, energy])
            guard workout?.sessionID == id else { return reset() }
            guard health.authorizationStatus(for: type) == .sharingAuthorized else { return failedStart() }

            let config = HKWorkoutConfiguration()
            config.activityType = .traditionalStrengthTraining
            config.locationType = .indoor
            let newSession = try HKWorkoutSession(healthStore: health, configuration: config)
            attach(newSession, to: id)
            let start = Date.now
            newSession.startActivity(with: start)
            try await newSession.associatedWorkoutBuilder().beginCollection(at: start)
            guard session === newSession, phase == .starting else { return }
            phase = .recording
            // The phone may have finished or discarded the workout during setup.
            if let workout { update(workout) }
        } catch {
            if phase == .starting { failedStart() }
        }
    }

    private func attach(_ active: HKWorkoutSession, to id: UUID) {
        owner = id
        UserDefaults.standard.set(id.uuidString, forKey: recoveryKey)
        session = active
        active.delegate = self
        let builder = active.associatedWorkoutBuilder()
        builder.dataSource = HKLiveWorkoutDataSource(healthStore: health, workoutConfiguration: active.workoutConfiguration)
        builder.delegate = self
    }

    func recover() async {
        guard phase == .idle else { return }
        phase = .starting
        do {
            guard let id = UserDefaults.standard.string(forKey: recoveryKey).flatMap(UUID.init(uuidString:)),
                  let recovered = try await health.recoverActiveWorkoutSession() else { return failedStart() }
            attach(recovered, to: id)
            phase = .recording
            if let workout { update(workout) }
        } catch { failedStart() }
    }

    private func failedStart() {
        session?.associatedWorkoutBuilder().discardWorkout()
        message = "Could not record. Check Health permissions."
        reset()
    }

    private func reset() {
        session?.delegate = nil
        if let session, session.state != .ended { session.end() }
        session = nil
        UserDefaults.standard.removeObject(forKey: recoveryKey)
        owner = nil
        discard = false
        finalizing = false
        bpm = nil
        kcal = nil
        phase = .idle
    }

    private func finish(_ active: HKWorkoutSession, at end: Date) async {
        guard session === active, !finalizing else { return }
        finalizing = true
        phase = .saving
        let builder = active.associatedWorkoutBuilder()
        defer { reset() }
        if discard {
            builder.discardWorkout()
            return
        }
        do {
            try await builder.endCollection(at: end)
            if try await builder.finishWorkout() == nil { message = "Could not save to Health." }
        } catch { message = "Could not save to Health." }
    }
}

extension HealthRecording: HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo state: HKWorkoutSessionState,
                                    from oldState: HKWorkoutSessionState, date: Date) {
        guard state == .stopped || state == .ended else { return }
        Task { @MainActor in await finish(workoutSession, at: date) }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor in
            guard session === workoutSession else { return }
            message = "Health recording interrupted."
            await finish(workoutSession, at: workoutSession.endDate ?? .now)
        }
    }

    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf types: Set<HKSampleType>) {
        Task { @MainActor in
            guard session?.associatedWorkoutBuilder() === workoutBuilder else { return }
            if types.contains(heart) {
                let rate = workoutBuilder.statistics(for: heart)?.mostRecentQuantity()
                bpm = rate.map { Int($0.doubleValue(for: .count().unitDivided(by: .minute())).rounded()) }
            }
            if types.contains(energy) {
                let total = workoutBuilder.statistics(for: energy)?.sumQuantity()
                kcal = total.map { Int($0.doubleValue(for: .kilocalorie()).rounded()) }
            }
        }
    }
}
