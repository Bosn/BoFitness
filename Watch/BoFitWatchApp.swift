import SwiftUI

@main
struct BoFitWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchDelegate.self) private var delegate
    @StateObject private var link = WatchLink()
    @Environment(\.scenePhase) private var scene

    var body: some Scene {
        WindowGroup {
            WatchTrainingView(link: link)
                .onChange(of: scene, initial: true) { _, value in link.foreground(value == .active) }
        }
    }
}

private enum EditField: String, Identifiable {
    case weight, reps
    var id: Self { self }
}

private struct WatchTrainingView: View {
    @ObservedObject var link: WatchLink
    @ObservedObject private var health = HealthRecording.shared
    @Environment(\.scenePhase) private var scene
    @AppStorage("healthPromptedWorkout") private var promptedID = ""
    @State private var recordingOffer: UUID?
    @State private var editor: EditField?
    @State private var confirming = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("spokenRecords") private var spokenRecords = true

    private let compact = WKInterfaceDevice.current().screenBounds.height < Theme.Wrist.compactHeight
    private var workout: WristWorkout { link.replica.visible }
    private func t(_ key: String) -> String { workout.text(key) }

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Space.xs) {
                if workout.sessionID != nil {
                    if let exercise = workout.exercise, let set = exercise.currentSet, let index = exercise.currentSetIndex {
                        working(set, number: index + 1, total: exercise.sets.count)
                    } else {
                        waiting
                    }
                    healthStatus
                    syncStatus
                    Button(role: .destructive) { confirming = true } label: {
                        Label(t("Finish workout"), systemImage: "flag.checkered")
                    }
                    .tint(Theme.danger)
                    .accessibilityIdentifier("watch.finish")
                } else {
                    idle
                }
                if let key = health.message {
                    Text(verbatim: t(key)).font(Theme.Wrist.label).foregroundStyle(Theme.caution)
                }
                Toggle(t("Speak records"), isOn: $spokenRecords)
                    .font(Theme.Wrist.label)
                    .tint(Theme.jade)
            }
            .padding(.horizontal, Theme.Space.xs)
        }
        .foregroundStyle(Theme.ink)
        .environment(\.locale, workout.locale)
        #if targetEnvironment(simulator)
        .onAppear {
            if let phase = ProcessInfo.processInfo.environment["BOFIT_WATCH_DEMO"] {
                editor = EditField(rawValue: phase)
            }
        }
        #endif
        .sheet(item: $editor) { field in
            if let set = workout.set {
                CrownEditor(workout: workout, set: set, field: field) { link.perform($0) }
            }
        }
        .onChange(of: workout.set) { previous, current in
            guard previous?.id != current?.id || previous?.weightKg != current?.weightKg ||
                  previous?.reps != current?.reps || previous?.status != current?.status else { return }
            // Never commit a stale editor into another set or overwrite a phone change.
            editor = nil
            confirming = false
        }
        .onChange(of: workout.sessionID, initial: true) { _, _ in
            confirming = false
            recordingOffer = nil
            offerRecording()
        }
        .onChange(of: scene) { _, _ in offerRecording() }
        .confirmationDialog(t("Record in Health?"), isPresented: Binding(
            get: { recordingOffer != nil }, set: { if !$0 { recordingOffer = nil } }
        ), titleVisibility: .visible, presenting: recordingOffer) { id in
            Button(t("Start recording")) {
                Task { await health.start(for: id) }
            }
            Button(t("Skip"), role: .cancel) {}
        } message: { _ in
            Text(verbatim: t("Record heart rate and calories in BoFit. End any other workout first."))
        }
        .confirmationDialog(t("Finish workout?"), isPresented: $confirming, titleVisibility: .visible) {
            Button(t("Finish workout"), role: .destructive) { link.perform(.finishWorkout) }
            Button(t("Cancel"), role: .cancel) {}
        } message: {
            Text(verbatim: workout.set?.status == .lifting ? t("The unfinished set will be skipped.") : t("Review your workout on iPhone."))
        }
        .alert(t("Sync"), isPresented: Binding(get: { link.issue != nil }, set: { if !$0 { link.issue = nil } })) {
            Button(t("OK")) { link.issue = nil }
        } message: { Text(verbatim: t(link.issue ?? "")) }
        .overlay {
            if let record = link.celebration, let kg = record.weightKg {
                WristRecordBanner(title: t("New weight record"), weight: workout.load(kg), motion: !reduceMotion)
                    .id(record.id)
                    .allowsHitTesting(false)
            }
        }
    }

    private func offerRecording() {
        guard link.shouldOfferRecording, scene == .active, health.phase == .idle,
              let id = workout.sessionID, promptedID != id.uuidString else { return }
        promptedID = id.uuidString
        recordingOffer = id
    }

    @ViewBuilder private var healthStatus: some View {
        switch health.phase {
        case .idle:
            Button { recordingOffer = workout.sessionID } label: {
                Label(t("Record in Health"), systemImage: "heart")
                    .font(Theme.Wrist.label)
            }
            .accessibilityIdentifier("watch.health")
        case .starting, .saving:
            Text(verbatim: health.phase == .starting ? t("Starting…") : t("Saving to Health…"))
                .font(Theme.Wrist.label)
        case .recording:
            HStack(spacing: Theme.Space.xs) {
                if let rate = health.bpm {
                    Text(verbatim: String(format: t("%lld bpm"), Int64(rate)))
                }
                if let kcal = health.kcal {
                    Text(verbatim: String(format: t("%lld kcal"), Int64(kcal)))
                }
                if health.bpm == nil && health.kcal == nil { Text(verbatim: t("Recording")) }
            }
            .font(Theme.Wrist.label).monospacedDigit().foregroundStyle(Theme.jade)
        }
    }

    private func working(_ set: WorkoutSet, number: Int, total: Int) -> some View {
        let resting = set.status == .resting
        let phase = resting ? t("Resting") : set.status == .lifting ? t("Lifting") : t("Ready")
        let color = resting ? Theme.rest : Theme.jade
        let position = Text(verbatim: "\(number)/\(total)").monospacedDigit()
            .accessibilityLabel(String(format: t("Set %1$lld of %2$lld"), Int64(number), Int64(total)))
        let name = Text(verbatim: workout.name)
            .font(Theme.Wrist.heading).lineLimit(1).minimumScaleFactor(0.7)
        let status = HStack(spacing: Theme.Space.xs) {
            if health.phase == .recording {
                Image(systemName: "heart.fill").accessibilityLabel(t("Recording"))
            }
            if set.isWarmup { Image(systemName: "flame.fill").accessibilityLabel(t("Warm-up set")) }
            Text(verbatim: phase).lineLimit(1).minimumScaleFactor(0.7)
            if !compact { position }
        }
        .font(Theme.Wrist.label).foregroundStyle(color)
        let clock = ElapsedClock(start: workout.phaseStart ?? .now)
            .font(compact ? Theme.Wrist.compactClock : Theme.Wrist.clock)
            .monospacedDigit().multilineTextAlignment(.center)
            .lineLimit(1).minimumScaleFactor(0.65)
            .foregroundStyle(color)
            .accessibilityIdentifier("watch.clock")
        return VStack(spacing: Theme.Space.xs) {
            if compact {
                HStack(spacing: Theme.Space.xs) {
                    name
                    position.font(Theme.Wrist.label).foregroundStyle(color).fixedSize()
                }
                HStack(spacing: Theme.Space.xs) {
                    status.layoutPriority(1)
                    clock
                }
            } else {
                name
                status
                clock
            }
            HStack(spacing: Theme.Space.xs) {
                fieldButton(.weight, value: set.weightKg.map(workout.load) ?? "— " + workout.unit.rawValue,
                            name: t("Weight"))
                fieldButton(.reps, value: "× \(set.reps)", name: t("Reps"))
            }
            switch set.status {
            case .planned: primary(t("Start set"), "play.fill", .start)
            case .lifting: primary(t("Complete set"), "checkmark", .complete)
            case .resting:
                if workout.hasNext { primary(t("Start next set"), "play.fill", .next) }
                else { primary(t("Finish exercise"), "checkmark", .finishExercise) }
            default: EmptyView()
            }
        }
    }

    private func fieldButton(_ field: EditField, value: String, name: String) -> some View {
        Button { editor = field } label: {
            Text(verbatim: value).font(Theme.Wrist.value).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.62)
                .frame(maxWidth: .infinity, minHeight: Theme.Layout.touchTarget)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.well))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityValue(value)
        .accessibilityIdentifier("watch." + field.rawValue)
    }

    private func primary(_ title: String, _ symbol: String, _ action: WristAction) -> some View {
        Button { link.perform(action) } label: {
            Label(title, systemImage: symbol)
                .lineLimit(1).minimumScaleFactor(0.7)
                .font(Theme.Wrist.heading).foregroundStyle(Theme.onAccent)
                .frame(maxWidth: .infinity, minHeight: Theme.Layout.touchTarget)
                .background(Theme.jade, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("watch.primary")
    }

    private var waiting: some View {
        VStack(spacing: Theme.Space.s) {
            if let start = workout.startedAt {
                ElapsedClock(start: start).font(Theme.Wrist.clock).monospacedDigit()
                    .multilineTextAlignment(.center).foregroundStyle(Theme.jade)
            }
            Text(verbatim: t("Choose an exercise on iPhone.")).font(Theme.Wrist.heading)
        }
    }

    private var idle: some View {
        VStack(spacing: Theme.Space.s) {
            Image(systemName: "dumbbell.fill").font(Theme.Wrist.clock).foregroundStyle(Theme.jade)
            Text(verbatim: link.replica.pending.isEmpty ? t("Start a workout on iPhone.") : t("Waiting to sync"))
                .font(Theme.Wrist.heading)
            Button { link.refresh() } label: {
                Label(link.reachable ? t("Sync") : t("iPhone offline"), systemImage: "arrow.triangle.2.circlepath")
            }
        }
        .multilineTextAlignment(.center)
    }

    @ViewBuilder private var syncStatus: some View {
        if !link.replica.pending.isEmpty || !link.reachable {
            Button { link.refresh() } label: {
                Label(link.replica.pending.isEmpty ? t("iPhone offline") : t("Waiting to sync"),
                      systemImage: "arrow.triangle.2.circlepath")
                    .font(Theme.Wrist.label).foregroundStyle(Theme.caution)
            }
        }
    }
}

private struct ElapsedClock: View {
    let start: Date

    var body: some View {
        TimelineView(.periodic(from: start, by: 1)) { context in
            Text(verbatim: TrainingClock.text(context.date.timeIntervalSince(start)))
        }
        .id(start)
    }
}

private struct CrownEditor: View {
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    let workout: WristWorkout
    let set: WorkoutSet
    let field: EditField
    let save: (WristAction) -> Void
    @State private var ticks = 0.0

    private var weight: Bool { field == .weight }
    private var lower: Double { weight ? -100000 : 1 - Double(set.reps) }
    private var upper: Double { weight ? 100000 : min(100000, Double(Int.max - set.reps)) }
    private var kg: Double { WristAdjustment.kilograms(from: set.weightKg ?? 0, ticks: Int(ticks.rounded())) }
    private var reps: Int { self.set.reps + Int(ticks.rounded()) }
    private var value: String { weight ? workout.load(kg) : String(reps) }

    var body: some View {
        VStack(spacing: Theme.Space.xs) {
            Text(verbatim: weight ? workout.text("Weight") : workout.text("Reps"))
                .font(Theme.Wrist.label).foregroundStyle(Theme.inkSecondary)
            Text(verbatim: value)
                .font(Theme.Wrist.clock).lineLimit(1).minimumScaleFactor(0.5)
                .monospacedDigit().foregroundStyle(Theme.jade)
                .accessibilityIdentifier("watch.editor.value")
            Text(verbatim: weight ? workout.text("Turn crown · 0.5 kg") : workout.text("Turn crown · 1 rep"))
                .font(Theme.Wrist.label).foregroundStyle(Theme.inkSecondary)
            HStack(spacing: Theme.Space.s) {
                Button { ticks = max(lower, ticks.rounded() - 1) } label: {
                    Image(systemName: "minus").accessibilityLabel(workout.text("Decrease"))
                }
                Button { ticks = min(upper, ticks.rounded() + 1) } label: {
                    Image(systemName: "plus").accessibilityLabel(workout.text("Increase"))
                }
            }
            Button(workout.text("Done")) {
                if ticks.rounded() != 0 || (weight && set.weightKg == nil) { save(weight ? .weight(kg) : .reps(reps)) }
                dismiss()
            }
            .tint(Theme.jade)
        }
        .focusable()
        .focused($focused)
        .digitalCrownRotation($ticks, from: lower, through: upper, by: 1, sensitivity: .medium,
                              isContinuous: false, isHapticFeedbackEnabled: true)
        .onAppear { focused = true }
    }
}

private struct WristRecordBanner: View {
    let title: String
    let weight: String
    let motion: Bool
    @State private var start = Date()

    var body: some View {
        ZStack {
            if motion { RecordFireworks(startedAt: start).ignoresSafeArea().accessibilityHidden(true) }
            VStack(spacing: Theme.Space.xs) {
                Label(title, systemImage: "trophy.fill").font(Theme.Wrist.label)
                Text(verbatim: weight).font(Theme.Wrist.heading).monospacedDigit()
            }
            .foregroundStyle(Theme.ember)
            .padding(Theme.Space.s)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.well))
        }
    }
}
