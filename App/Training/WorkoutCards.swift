import SwiftUI

/// The current phase by name, symbol and color, its clock, and the workout time beside it.
struct WorkoutPhaseCard: View {
    let session: WorkoutSession
    var compact = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            card(at: context.date)
        }
    }

    private var currentSet: WorkoutSet? {
        session.currentExercise?.currentSet
    }

    private var phase: Phase {
        Phase(currentSet?.status)
    }

    // Lifting counts from the start of the set, rest from its completion, and preparation from the last boundary.
    private var anchor: Date {
        let current: WorkoutSet? = currentSet
        switch current?.status {
        case .lifting:
            return current?.startedAt ?? session.startedAt
        case .resting:
            return current?.completedAt ?? session.startedAt
        default:
            let lastSet: WorkoutSet? = session.currentExercise?.sets.last(where: { $0.interruptedAt != nil || $0.restEndedAt != nil })
            let lastBoundary: Date? = lastSet?.restEndedAt ?? lastSet?.interruptedAt
            let lastExerciseEnd: Date? = session.exercises.last(where: { $0.endedAt != nil })?.endedAt
            return lastBoundary ?? lastExerciseEnd ?? session.startedAt
        }
    }

    private var tint: Color? {
        phase == .preparation ? nil : phase.tint
    }

    private func card(at now: Date) -> some View {
        let clock: String = TrainingClock.text(now.timeIntervalSince(anchor))
        let total: String = TrainingClock.text(now.timeIntervalSince(session.startedAt))
        return Card(tint: tint, padding: Theme.Space.l + Theme.Space.xs, spacing: Theme.Space.s) {
            header(total: total)
            clockText(clock)
        }
    }

    private func header(total: String) -> some View {
        HStack(alignment: .center, spacing: Theme.Space.s) {
            Pill(phase.name, systemImage: phase.symbol, tint: phase.tint, filled: phase != .preparation)
            Spacer(minLength: Theme.Space.s)
            workoutTime(total)
        }
    }

    private func clockText(_ clock: String) -> some View {
        Numeral(clock, role: compact ? .hero : .clock)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: phase.name))
            .accessibilityValue(Text(verbatim: clock))
            .accessibilityIdentifier("training.phaseElapsed")
    }

    private func workoutTime(_ text: String) -> some View {
        HStack(spacing: Theme.Space.xs) {
            Image(systemName: "clock")
                .accessibilityHidden(true)
            Text(verbatim: text)
                .monospacedDigit()
        }
        .font(Theme.Fonts.footnote)
        .foregroundStyle(Theme.inkSecondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: L("Workout time")))
        .accessibilityValue(Text(verbatim: text))
    }
}

/// The exercise being worked: its primary muscle, its name and its weight convention.
struct WorkoutExerciseHeader: View {
    let definition: ExerciseDefinition

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Eyebrow(TrainingLabels.muscle(definition.primaryMuscle), tint: Theme.jade)
            Text(verbatim: definition.name(language: AppLanguage.resolvedCode))
                .font(Theme.Fonts.title1)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: TrainingLabels.convention(definition.convention))
                .font(Theme.Fonts.footnote)
                .foregroundStyle(Theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The position of the working set in the plan, in words and as a meter, and what a touch does in this phase.
struct WorkoutSetProgress: View {
    let exercise: WorkoutExercise
    let index: Int
    let status: SetStatus

    private var positionText: String {
        String(format: L("Set %1$lld of %2$lld"), Int64(index + 1), Int64(exercise.sets.count))
    }

    private var steps: [SetMeter.Step] {
        exercise.sets.map { item in
            switch item.status {
            case .resting, .completed: .completed
            case .lifting: .current
            case .planned: .upcoming
            case .skipped: .skipped
            }
        }
    }

    private var hint: String? {
        switch status {
        case .planned: return L("Set the planned weight and reps, then start the set.")
        case .lifting: return L("When you finish, tap Complete set. Rest starts at that moment.")
        case .resting: return L("Rest is running. Correct the result if it differs from the plan.")
        case .completed, .skipped: return nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text(verbatim: positionText)
                .font(Theme.Fonts.title3)
            SetMeter(steps: steps)
            if let hint {
                Text(verbatim: hint)
                    .font(Theme.Fonts.footnote)
                    .foregroundStyle(Theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("training.hint")
            }
        }
    }
}

/// An input well for the weight or repetitions of the working set. Opening it never changes the phase.
struct WorkoutEntryWell: View {
    let label: String
    let number: String
    let unit: String?
    let value: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            content
        }
        .buttonStyle(.boWell())
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityValue(Text(verbatim: value))
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            HStack(spacing: Theme.Space.xs) {
                Eyebrow(label)
                Spacer(minLength: Theme.Space.xs)
                Image(systemName: "pencil")
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.inkSecondary)
                    .accessibilityHidden(true)
            }
            reading
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .inputWell()
        .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.well, style: .continuous))
    }

    private var reading: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.xs) {
            Numeral(number, role: .value)
            if let unit {
                Text(verbatim: unit)
                    .font(Theme.Fonts.callout)
                    .foregroundStyle(Theme.inkSecondary)
            }
        }
    }
}

/// The latest workout and all-time results, each with the load and reps of the actual set.
struct WorkoutHistoryReference: View {
    @Environment(\.weightUnit) private var unit
    let history: ExerciseHistory
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Columns(wide: !typeSize.isAccessibilitySize, spacing: Theme.Space.m) {
            group(L("Previous workout"), performance: history.previous)
                .accessibilityIdentifier("training.previousPerformance")
            group(L("All-time best"), performance: history.allTime)
                .accessibilityIdentifier("training.allTimePerformance")
        }
    }

    private func group(_ title: String, performance: ExercisePerformance) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Eyebrow(title)
                .accessibilityAddTraits(.isHeader)
            if performance.heaviest?.id == performance.highestReps.id {
                entry(L("Heaviest and highest reps"), set: performance.highestReps)
            } else {
                if let heavy = performance.heaviest { entry(L("Heaviest set"), set: heavy) }
                entry(L("Highest reps"), set: performance.highestReps)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private func entry(_ label: String, set: WorkoutSet) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(verbatim: label)
                .font(Theme.Fonts.caption)
                .foregroundStyle(Theme.inkSecondary)
            Text(verbatim: unit.result(set))
                .font(Theme.Fonts.calloutStrong)
                .monospacedDigit()
            if let date = set.completedAt {
                Text(verbatim: displayDate(date))
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.inkTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// One row of the set plan: its number, its result and its status in words and as a symbol. An editable row
/// marks that its result can be corrected.
struct WorkoutSetPlanRow: View {
    @Environment(\.weightUnit) private var unit
    let number: Int
    let item: WorkoutSet
    let current: Bool
    var editable = false

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            badge
            result
            Spacer(minLength: Theme.Space.s)
            Pill(statusText, systemImage: statusSymbol, tint: statusTint)
            if editable {
                CorrectionMark()
            }
        }
        .foregroundStyle(Theme.ink)
        .frame(minHeight: Theme.Layout.touchTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var badge: some View {
        Text(verbatim: String(number))
            .font(Theme.Fonts.calloutStrong)
            .monospacedDigit()
            .foregroundStyle(current ? Theme.jade : Theme.inkSecondary)
            .frame(minWidth: 28, minHeight: 28)
            .background(current ? Theme.soft(Theme.jade) : Theme.sunken, in: Circle())
    }

    private var result: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs / 2) {
            Text(verbatim: unit.result(item))
                .font(Theme.Fonts.callout.weight(.medium))
                .monospacedDigit()
            if item.completedAt != nil {
                Text(verbatim: TrainingLabels.difficulty(item.difficulty))
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.inkSecondary)
            }
            if item.isWarmup {
                Text(verbatim: L("Warm-up set"))
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.inkSecondary)
            }
        }
    }

    private var statusText: String {
        switch item.status {
        case .planned: return L("Planned")
        case .lifting: return L("Lifting")
        case .resting: return L("Resting")
        case .completed: return L("Completed")
        case .skipped: return L("Skipped")
        }
    }

    private var statusSymbol: String {
        switch item.status {
        case .planned: return "circle"
        case .lifting: return "figure.strengthtraining.traditional"
        case .resting: return "timer"
        case .completed: return "checkmark"
        case .skipped: return "forward.end"
        }
    }

    private var statusTint: Color {
        switch item.status {
        case .planned: return Theme.inkTertiary
        case .lifting: return Theme.jade
        case .resting: return Theme.rest
        case .completed: return Theme.success
        case .skipped: return Theme.inkTertiary
        }
    }
}

/// What to do between exercises: the muscles of the workout and the next step.
struct WorkoutNextExerciseIntro: View {
    let muscles: [Muscle]

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Eyebrow(TrainingLabels.muscles(muscles), tint: Theme.jade)
            Text(verbatim: L("Choose the next exercise"))
                .font(Theme.Fonts.title1)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: L("Choosing an exercise and setting up equipment counts as preparation."))
                .font(Theme.Fonts.footnote)
                .foregroundStyle(Theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The exercises already finished in this workout, with their time and each completed set, which can be corrected.
struct WorkoutFinishedCard: View {
    @EnvironmentObject private var store: WorkoutStore
    let sessionID: UUID
    let exercises: [WorkoutExercise]
    let correct: (SetCorrection) -> Void

    var body: some View {
        Card {
            CardTitle(L("Finished exercises"), systemImage: "checklist")
            ForEach(exercises) { exercise in
                row(exercise)
            }
        }
    }

    private func row(_ exercise: WorkoutExercise) -> some View {
        let completed: [WorkoutSet] = exercise.sets.filter { $0.status == .completed }
        let definition: ExerciseDefinition? = store.definition(id: exercise.exerciseID)
        let name: String = definition?.name(language: AppLanguage.resolvedCode) ?? exercise.exerciseID
        let elapsed: String = TrainingClock.text(exercise.timing(at: Date()).elapsed)
        let detail: String = setCountText(completed.count) + " · " + elapsed
        return VStack(alignment: .leading, spacing: Theme.Space.xs) {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(verbatim: name)
                    .font(Theme.Fonts.calloutStrong)
                Text(verbatim: detail)
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.inkSecondary)
                    .monospacedDigit()
            }
            .accessibilityElement(children: .combine)
            if let definition {
                ForEach(Array(completed.enumerated()), id: \.element.id) { item in
                    SetCorrectionMenu(reference: SetReference(sessionID: sessionID, exerciseID: exercise.id,
                                                              setID: item.element.id),
                                      set: item.element, definition: definition, correct: correct) {
                        RecordedSetLine(number: item.offset + 1, item: item.element)
                    }
                    .accessibilityIdentifier("training.finished." + exercise.exerciseID + ".set." + String(item.offset + 1))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A request to correct the weight or the repetitions of one completed set.
struct SetCorrection: Identifiable {
    let reference: SetReference
    let field: SetEntryField
    let initial: WorkoutSet
    let definition: ExerciseDefinition
    var id: String { reference.setID.uuidString + "." + field.rawValue }
}

/// The pencil that marks a recorded result as correctable.
struct CorrectionMark: View {
    var body: some View {
        Image(systemName: "pencil")
            .font(Theme.Fonts.caption)
            .foregroundStyle(Theme.inkSecondary)
            .accessibilityHidden(true)
    }
}

/// One completed set in a compact line: its number, its result and the correction mark.
struct RecordedSetLine: View {
    @Environment(\.weightUnit) private var unit
    let number: Int
    let item: WorkoutSet

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
            Text(verbatim: String(format: L("Set %lld"), Int64(number)))
                .foregroundStyle(Theme.inkSecondary)
            Text(verbatim: unit.result(item))
                .fontWeight(.semibold)
                .monospacedDigit()
            if item.isWarmup {
                Text(verbatim: L("Warm-up set"))
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.inkSecondary)
            }
            Spacer(minLength: Theme.Space.s)
            CorrectionMark()
        }
        .font(Theme.Fonts.callout)
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, minHeight: Theme.Layout.touchTarget, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A completed set that offers to correct its weight or its repetitions. A correction changes only the result:
/// never the phase, the timing or any other set.
struct SetCorrectionMenu<Content: View>: View {
    let reference: SetReference
    let set: WorkoutSet
    let definition: ExerciseDefinition
    let correct: (SetCorrection) -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        Menu {
            Button {
                correct(SetCorrection(reference: reference, field: .weight, initial: set, definition: definition))
            } label: {
                Label { Text(verbatim: L("Correct weight")) } icon: { Image(systemName: "scalemass") }
            }
            .accessibilityIdentifier("set.correct.weight")
            Button {
                correct(SetCorrection(reference: reference, field: .reps, initial: set, definition: definition))
            } label: {
                Label { Text(verbatim: L("Correct reps")) } icon: { Image(systemName: "number") }
            }
            .accessibilityIdentifier("set.correct.reps")
        } label: {
            content()
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityHint(Text(verbatim: L("Correct the weight or reps of this set.")))
    }
}

extension View {
    /// Presents the weight or repetitions editor for a completed set while `correction` is set.
    func setCorrectionSheet(_ correction: Binding<SetCorrection?>) -> some View {
        sheet(item: correction) { item in
            SetEntrySheet(field: item.field, initial: item.initial, definition: item.definition,
                          target: .recorded(item.reference))
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }
}
