import SwiftUI

/// Everything recorded for one finished workout: its totals and time by phase, new bests, reflections and every
/// completed set, whose weight and repetitions can be corrected. Shown in History and beside the evidence on Insights.
struct WorkoutDetails: View {
    @EnvironmentObject private var store: WorkoutStore
    let session: WorkoutSession
    @State private var editing = false
    @State private var correction: SetCorrection?

    init(session: WorkoutSession) {
        self.session = session
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            DetailsHeaderCard(session: session)
            CopyWorkoutButton(session: session)
            PersonalBestsCard(session: session)
            ReflectionsCard(session: session, onEdit: { editing = true })
            exerciseCards(bestSetIDs)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $editing) { WorkoutReflectionEditor(sessionID: session.id) }
        .setCorrectionSheet($correction)
    }

    private var bestSetIDs: Set<UUID> {
        Set(store.personalBests(in: session).map { $0.set.id })
    }

    private func exerciseCards(_ bests: Set<UUID>) -> some View {
        ForEach(session.exercises) { exercise in
            ExerciseSetsCard(sessionID: session.id, exercise: exercise, bestSetIDs: bests) { correction = $0 }
        }
    }
}

/// The date, the muscles, the totals and the time by phase of a workout.
private struct DetailsHeaderCard: View {
    let session: WorkoutSession

    private var timing: WorkoutTiming {
        session.timing(at: session.endedAt ?? .now)
    }

    private var stats: [StatGroup.Item] {
        [
            StatGroup.Item(id: "elapsed", label: L("Elapsed"), value: TrainingClock.text(timing.elapsed)),
            StatGroup.Item(id: "sets", label: L("Completed sets"), value: String(session.completedSets.count)),
            StatGroup.Item(id: "exercises", label: L("Exercises"), value: String(session.exercises.count))
        ]
    }

    var body: some View {
        Card {
            Eyebrow(displayDate(session.startedAt))
            Text(verbatim: muscleTitle(session))
                .font(Theme.Fonts.title1)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            StatGroup(stats)
            Hairline()
            TimeSplit(timing: timing)
        }
    }
}

/// The reflections before and after a workout, with the way to edit them.
private struct ReflectionsCard: View {
    let session: WorkoutSession
    let onEdit: () -> Void

    var body: some View {
        Card {
            header
            before
            Hairline()
            after
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: Theme.Space.s) {
            CardTitle(L("Personal reflections"))
            Spacer(minLength: Theme.Space.s)
            Button(action: onEdit) {
                Text(verbatim: L("Edit"))
            }
            .buttonStyle(.boGhost)
            .accessibilityIdentifier("history.editReflection")
        }
    }

    private var before: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text(verbatim: L("Before training"))
                .font(Theme.Fonts.calloutStrong)
            if let feeling = session.pre.feeling {
                Pill(TrainingLabels.preFeeling(feeling), tint: Theme.inkSecondary)
            }
            if !session.pre.note.isEmpty {
                note(session.pre.note)
            }
            if session.pre.feeling == nil && session.pre.note.isEmpty {
                noEntry
            }
        }
    }

    private var feelings: [PostFeeling] {
        PostFeeling.allCases.filter { session.post.feelings.contains($0) }
    }

    private var hasAfterEntry: Bool {
        !feelings.isEmpty || session.post.recovery || !session.post.note.isEmpty
    }

    private var after: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text(verbatim: L("After training"))
                .font(Theme.Fonts.calloutStrong)
            if !feelings.isEmpty || session.post.recovery {
                afterPills
            }
            if !session.post.note.isEmpty {
                note(session.post.note)
            }
            if !hasAfterEntry {
                noEntry
            }
        }
    }

    private var afterPills: some View {
        FlowLayout {
            ForEach(feelings, id: \.self) { feeling in
                Pill(TrainingLabels.postFeeling(feeling), tint: Theme.inkSecondary)
            }
            if session.post.recovery {
                Pill(L("Recovery workout"), tint: Theme.jade)
            }
        }
    }

    // The note is the lifter's own text and stays exactly as stored.
    private func note(_ text: String) -> some View {
        Text(verbatim: text)
            .font(Theme.Fonts.body)
            .foregroundStyle(Theme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }

    private var noEntry: some View {
        Text(verbatim: L("No entry"))
            .font(Theme.Fonts.callout)
            .foregroundStyle(Theme.inkSecondary)
    }
}

/// One exercise of a workout and each of its completed sets, marking a new best. A set opens its corrections.
private struct ExerciseSetsCard: View {
    @Environment(\.weightUnit) private var unit
    @EnvironmentObject private var store: WorkoutStore
    let sessionID: UUID
    let exercise: WorkoutExercise
    let bestSetIDs: Set<UUID>
    let correct: (SetCorrection) -> Void

    private var completed: [WorkoutSet] {
        exercise.sets.filter { $0.status == .completed }
    }

    private var definition: ExerciseDefinition? {
        store.definition(id: exercise.exerciseID)
    }

    var body: some View {
        Card {
            header
            ForEach(Array(completed.enumerated()), id: \.element.id) { item in
                Hairline()
                correctableRow(item.element, number: item.offset + 1)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(verbatim: definition?.name(language: AppLanguage.resolvedCode) ?? exercise.exerciseID)
                    .font(Theme.Fonts.title3)
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let definition {
                    Text(verbatim: TrainingLabels.convention(definition.convention))
                        .font(Theme.Fonts.caption)
                        .foregroundStyle(Theme.inkSecondary)
                }
            }
            Spacer(minLength: Theme.Space.s)
            Text(verbatim: setCountText(completed.count))
                .font(Theme.Fonts.callout)
                .foregroundStyle(Theme.inkSecondary)
                .monospacedDigit()
        }
    }

    @ViewBuilder
    private func correctableRow(_ set: WorkoutSet, number: Int) -> some View {
        if let definition {
            SetCorrectionMenu(reference: SetReference(sessionID: sessionID, exerciseID: exercise.id, setID: set.id),
                              set: set, definition: definition, correct: correct) {
                setRow(set, number: number, editable: true)
            }
            .accessibilityIdentifier("history.set." + exercise.exerciseID + "." + String(number))
        } else {
            setRow(set, number: number, editable: false)
        }
    }

    private func setRow(_ set: WorkoutSet, number: Int, editable: Bool) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                Text(verbatim: String(format: L("Set %lld"), Int64(number)))
                    .foregroundStyle(Theme.inkSecondary)
                Text(verbatim: unit.result(set))
                    .fontWeight(.semibold)
                    .monospacedDigit()
                if bestSetIDs.contains(set.id) {
                    Pill(L("New best"), systemImage: "trophy", tint: Theme.ember)
                }
                Spacer(minLength: Theme.Space.s)
                Text(verbatim: TrainingLabels.difficulty(set.difficulty))
                if editable {
                    CorrectionMark()
                }
            }
            .font(Theme.Fonts.callout)
            .foregroundStyle(Theme.ink)
            Text(verbatim: set.isWarmup ? L("Warm-up set") + " · " + timesLine(set) : timesLine(set))
                .font(Theme.Fonts.caption)
                .foregroundStyle(Theme.inkSecondary)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, minHeight: Theme.Layout.touchTarget, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func timesLine(_ set: WorkoutSet) -> String {
        L("Exertion") + " " + TrainingClock.text(set.exertionSeconds)
            + " · " + L("Rest") + " " + TrainingClock.text(set.restSeconds)
    }
}

/// The new personal bests of a finished workout, each with the earlier set it beat and that set's date.
/// Draws nothing when the workout set no new best.
struct PersonalBestsCard: View {
    @Environment(\.weightUnit) private var unit
    @EnvironmentObject private var store: WorkoutStore
    private let session: WorkoutSession

    init(session: WorkoutSession) {
        self.session = session
    }

    var body: some View {
        content(store.personalBests(in: session))
    }

    @ViewBuilder
    private func content(_ bests: [PersonalBest]) -> some View {
        if !bests.isEmpty {
            Card(tint: Theme.ember) {
                Eyebrow(L("New bests"), tint: Theme.ember)
                ForEach(bests) { best in
                    row(best)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("training.bests")
        }
    }

    private func row(_ best: PersonalBest) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(verbatim: exerciseName(best.exerciseID))
                .font(Theme.Fonts.title3)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: unit.result(best.set))
                .font(Theme.Fonts.calloutStrong)
                .foregroundStyle(Theme.ink)
                .monospacedDigit()
            Text(verbatim: previousLine(best))
                .font(Theme.Fonts.caption)
                .foregroundStyle(Theme.inkSecondary)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func exerciseName(_ id: String) -> String {
        store.definition(id: id)?.name(language: AppLanguage.resolvedCode) ?? id
    }

    private func previousLine(_ best: PersonalBest) -> String {
        var evidence = unit.result(best.previous)
        if let date = best.previous.completedAt {
            evidence += " · " + displayDate(date, includeTime: false)
        }
        return String(format: L("Previous best: %@"), evidence)
    }
}
