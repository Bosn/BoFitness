import SwiftUI

enum SetEntryField: String, Identifiable {
    case reps, weight
    var id: Self { self }
}

/// The workout in progress: the phase and its clock, the working set and the one next step of the phase.
struct ActiveTrainingView: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dynamicTypeSize) private var typeSize
    var session: WorkoutSession
    @State private var catalogOpen = false
    @State private var field: SetEntryField?
    @State private var correction: SetCorrection?
    @State private var discardAsked = false
    @State private var weightRecord: WorkoutSet?

    var body: some View {
        PageScaffold(title: nil) { layout in
            content(layout)
        } action: { _ in
            HStack(spacing: Theme.Space.s) {
                primaryAction
                finishWorkoutAction
            }
        }
        .overlay(alignment: .top) {
            if let weightRecord {
                WeightRecordCelebration(load: weightValue(weightRecord))
                    .id(weightRecord.id)
                    .allowsHitTesting(false)
            }
        }
        .task(id: weightRecord?.id) {
            guard let id = weightRecord?.id else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled && weightRecord?.id == id { weightRecord = nil }
        }
        .toolbar(.visible, for: .navigationBar)
        .navigationTitle(Text(verbatim: L("Workout")))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                moreMenu
            }
        }
        .confirmationDialog(Text(verbatim: L("Discard this workout?")), isPresented: $discardAsked,
                            titleVisibility: .visible) {
            discardButtons
        } message: {
            Text(verbatim: L("Its sets and timing will not be saved. This cannot be undone."))
        }
        .sheet(isPresented: $catalogOpen) {
            TrainingCatalogPicker(muscles: session.pre.muscles)
        }
        .sheet(item: $field) { entryField in
            if let exercise = store.active?.currentExercise,
               let definition = store.definition(id: exercise.exerciseID),
               let set = exercise.currentSet {
                SetEntrySheet(field: entryField, initial: set, definition: definition)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
        }
        .setCorrectionSheet($correction)
    }

    // MARK: Page

    @ViewBuilder
    private func content(_ layout: PageLayout) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            if !layout.short || session.currentExercise == nil {
                WorkoutPhaseCard(session: session, compact: false)
            }
            if let exercise = session.currentExercise, let definition = store.definition(id: exercise.exerciseID) {
                exerciseColumns(exercise, definition: definition, layout: layout)
            } else {
                nextExerciseCard
            }
            finishedCard
        }
    }

    private func exerciseColumns(_ exercise: WorkoutExercise, definition: ExerciseDefinition,
                                 layout: PageLayout) -> some View {
        Columns(wide: layout.twoColumns, spacing: Theme.Space.m) {
            setCard(exercise, definition: definition)
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                if layout.short {
                    WorkoutPhaseCard(session: session, compact: true)
                }
                setPlanCard(exercise)
            }
        }
    }

    private var nextExerciseCard: some View {
        Card(spacing: Theme.Space.l) {
            WorkoutNextExerciseIntro(muscles: session.pre.muscles)
        }
    }

    @ViewBuilder
    private var finishedCard: some View {
        let finished: [WorkoutExercise] = session.exercises.filter { $0.endedAt != nil }
        if !finished.isEmpty {
            WorkoutFinishedCard(sessionID: session.id, exercises: finished) { correction = $0 }
        }
    }

    // MARK: Toolbar

    private var moreMenu: some View {
        Menu {
            Button(role: .destructive) {
                discardAsked = true
            } label: {
                Label { Text(verbatim: L("Discard workout")) } icon: { Image(systemName: "trash") }
            }
            .accessibilityIdentifier("training.discard")
        } label: {
            Image(systemName: "ellipsis")
                .frame(minWidth: Theme.Layout.touchTarget, minHeight: Theme.Layout.touchTarget)
        }
        .accessibilityLabel(Text(verbatim: L("More")))
        .accessibilityIdentifier("training.more")
    }

    @ViewBuilder
    private var discardButtons: some View {
        Button(role: .destructive) {
            store.discardWorkout()
        } label: {
            Text(verbatim: L("Discard workout"))
        }
        .accessibilityIdentifier("training.discard.confirm")
        Button(role: .cancel) {
        } label: {
            Text(verbatim: L("Cancel"))
        }
    }

    // MARK: The working set

    // Editing the working set never changes its phase: only Complete set starts rest.
    private func setCard(_ exercise: WorkoutExercise, definition: ExerciseDefinition) -> some View {
        Card(spacing: Theme.Space.m) {
            WorkoutExerciseHeader(definition: definition)
            if let set = exercise.currentSet, let index = exercise.currentSetIndex {
                Hairline()
                WorkoutSetProgress(exercise: exercise, index: index, status: set.status)
                if let reference = exercise.referenceWeight, index == 0 {
                    referenceLabel(reference)
                }
                wells(set)
                warmupChoice(exercise, set: set, index: index)
                difficultyChoice(set)
                Hairline()
                if let history = store.exerciseHistory(id: exercise.exerciseID) {
                    WorkoutHistoryReference(history: history)
                } else {
                    Text(verbatim: L("No previous working sets"))
                        .font(Theme.Fonts.footnote)
                        .foregroundStyle(Theme.inkSecondary)
                }
            }
        }
    }

    private func referenceLabel(_ reference: Double) -> some View {
        Label {
            Text(verbatim: "\(L("Starting reference")) · \(trainingWeightText(reference)) kg")
        } icon: {
            Image(systemName: "sparkles")
        }
        .font(Theme.Fonts.caption)
        .foregroundStyle(Theme.inkSecondary)
    }

    private func weightValue(_ set: WorkoutSet) -> String {
        set.weightKg.map { trainingWeightText($0) + " kg" } ?? "—"
    }

    private func wells(_ set: WorkoutSet) -> some View {
        Columns(wide: !typeSize.isAccessibilitySize, spacing: Theme.Space.m) {
            WorkoutEntryWell(label: L("Weight"),
                             number: set.weightKg.map { trainingWeightText($0) } ?? "—",
                             unit: set.weightKg == nil ? nil : "kg",
                             value: weightValue(set),
                             action: { field = .weight })
                .accessibilityIdentifier("training.weight")
            WorkoutEntryWell(label: L("Reps"),
                             number: String(set.reps),
                             unit: nil,
                             value: String(set.reps),
                             action: { field = .reps })
                .accessibilityIdentifier("training.reps")
        }
    }

    private func difficultyChoice(_ set: WorkoutSet) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Eyebrow(L("Difficulty"))
            FlowLayout {
                ForEach(Difficulty.allCases, id: \.self) { difficulty in
                    Chip(title: TrainingLabels.difficulty(difficulty), selected: set.difficulty == difficulty) {
                        store.setDifficulty(difficulty)
                    }
                    .accessibilityIdentifier("training.difficulty." + difficulty.rawValue)
                }
            }
        }
    }

    @ViewBuilder
    private func warmupChoice(_ exercise: WorkoutExercise, set: WorkoutSet, index: Int) -> some View {
        if exercise.canMarkWarmup(at: index) {
            Toggle(isOn: Binding(get: { set.isWarmup }, set: { store.setWarmup($0) })) {
                Text(verbatim: L("Warm-up set"))
                    .font(Theme.Fonts.callout)
            }
            .tint(Theme.jade)
            .frame(minHeight: Theme.Layout.touchTarget)
            .accessibilityIdentifier("training.warmup")
        } else if set.isWarmup {
            Pill(L("Warm-up set"), systemImage: "flame", tint: Theme.inkSecondary)
        }
    }

    private func completeSet() {
        store.completeSet { record in
            weightRecord = record
            AccessibilityNotification.Announcement(L("New weight record") + " · " + weightValue(record)).post()
        }
    }

    // MARK: The next step

    private var finishWorkoutAction: some View {
        Button { store.finishWorkout() } label: {
            Text(verbatim: typeSize >= .xLarge ? L("Finish") : L("Finish workout"))
                .multilineTextAlignment(.center)
        }
        .buttonStyle(.boSecondaryLarge)
        .accessibilityLabel(Text(verbatim: L("Finish workout")))
        .accessibilityIdentifier("training.finish")
    }

    @ViewBuilder
    private var primaryAction: some View {
        if let exercise = session.currentExercise, store.definition(id: exercise.exerciseID) != nil {
            nextAction(exercise)
        } else {
            addExerciseAction
        }
    }

    private var addExerciseAction: some View {
        PrimaryAction(title: L("Add exercise"), icon: "plus") { catalogOpen = true }
            .accessibilityIdentifier("training.addExercise")
    }

    @ViewBuilder private func nextAction(_ exercise: WorkoutExercise) -> some View {
        if let set = exercise.currentSet, let index = exercise.currentSetIndex {
            switch set.status {
            case .planned:
                PrimaryAction(title: index == 0 ? L("Start first set") : L("Start set"), icon: "play.fill") {
                    store.startSet()
                }
                .accessibilityIdentifier("training.startSet")
            case .lifting:
                PrimaryAction(title: L("Complete set"), icon: "checkmark", action: completeSet)
                    .accessibilityIdentifier("training.completeSet")
            case .resting:
                if exercise.sets.dropFirst(index + 1).contains(where: { $0.status == .planned }) {
                    PrimaryAction(title: L("Start next set"), icon: "play.fill") { store.startNextSet() }
                        .accessibilityIdentifier("training.startNextSet")
                } else {
                    finishExerciseAction
                }
            case .completed, .skipped:
                EmptyView()
            }
        } else {
            finishExerciseAction
        }
    }

    private var finishExerciseAction: some View {
        PrimaryAction(title: L("Finish exercise"), icon: "checkmark") { store.finishExercise() }
            .accessibilityIdentifier("training.finishExercise")
    }

    // MARK: Set plan

    private func setPlanCard(_ exercise: WorkoutExercise) -> some View {
        Card(spacing: Theme.Space.m) {
            setPlanHeader
            ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { index, set in
                setPlanRow(exercise, set: set, number: index + 1)
            }
            setPlanControls(exercise)
        }
    }

    // A completed set opens its corrections; the working set is edited in the set card above.
    @ViewBuilder
    private func setPlanRow(_ exercise: WorkoutExercise, set: WorkoutSet, number: Int) -> some View {
        let row = WorkoutSetPlanRow(number: number, item: set, current: set.id == exercise.currentSet?.id,
                                    editable: set.status == .completed)
        if set.status == .completed, let definition = store.definition(id: exercise.exerciseID) {
            SetCorrectionMenu(reference: SetReference(sessionID: session.id, exerciseID: exercise.id, setID: set.id),
                              set: set, definition: definition, correct: { correction = $0 }) {
                row
            }
            .accessibilityIdentifier("training.plan.set." + String(number))
        } else {
            row
        }
    }

    private var setPlanHeader: some View {
        HStack(spacing: Theme.Space.s) {
            CardTitle(L("Set plan"), systemImage: "list.bullet")
            Spacer(minLength: Theme.Space.s)
            Button { store.addSet() } label: {
                Label { Text(verbatim: L("Add set")) } icon: { Image(systemName: "plus") }
            }
            .buttonStyle(.boGhost)
            .accessibilityIdentifier("training.addSet")
        }
    }

    // Skip is offered unless the set is resting with a result it can complete; Finish exercise is a chip unless
    // the pinned action already offers it, so the identifier is never on two visible controls.
    @ViewBuilder
    private func setPlanControls(_ exercise: WorkoutExercise) -> some View {
        if let set = exercise.currentSet {
            let hasLater = exercise.sets.dropFirst((exercise.currentSetIndex ?? 0) + 1).contains { $0.status == .planned }
            let canSkip = set.status != .resting || (set.weightKg == nil && store.definition(id: exercise.exerciseID)?.convention != .bodyweight)
            let showFinish = set.status != .resting || hasLater
            if canSkip || showFinish {
                Hairline()
                FlowLayout {
                    if canSkip {
                        Chip(title: L("Skip set"), symbol: "forward.end") { store.skipSet() }
                            .accessibilityIdentifier("training.skipSet")
                    }
                    if showFinish {
                        Chip(title: L("Finish exercise"), symbol: "checkmark") { store.finishExercise() }
                            .accessibilityIdentifier("training.finishExercise")
                    }
                }
            }
        }
    }
}

func trainingSetText(_ set: WorkoutSet) -> String {
    if let weight = set.weightKg {
        return "\(trainingWeightText(weight)) kg × \(set.reps)"
    }
    return repCountText(set.reps)
}
