import SwiftUI

/// The exercise picker: search the catalog, add an exercise, create a custom one or delete an unused custom one.
struct TrainingCatalogPicker: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    let muscles: [Muscle]
    @State private var query = ""
    @State private var customOpen = false

    var body: some View {
        NavigationStack {
            List {
                searchField
                    // The field is one touch target tall, not a full list row.
                    .listRowInsets(EdgeInsets(top: 0, leading: Theme.Space.l, bottom: 0, trailing: Theme.Space.s))
                    .listRowBackground(Theme.sunken)
                if typeSize >= .xLarge {
                    Button { customOpen = true } label: {
                        Label { Text(verbatim: L("Custom exercise")) } icon: { Image(systemName: "plus") }
                            .frame(minHeight: Theme.Layout.touchTarget)
                    }
                    .accessibilityIdentifier("catalog.custom")
                    .listRowBackground(Theme.surface)
                }
                resultsSection
                    .listRowBackground(Theme.surface)
            }
            .foregroundStyle(Theme.ink)
            .scrollContentBackground(.hidden)
            .background(Theme.canvas)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(Text(verbatim: L("Add exercise")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .frame(minWidth: Theme.Layout.touchTarget, minHeight: Theme.Layout.touchTarget)
                    }
                    .accessibilityLabel(Text(verbatim: L("Close")))
                }
                if typeSize < .xLarge {
                    ToolbarItem(placement: .primaryAction) {
                        Button { customOpen = true } label: { Text(verbatim: L("Custom exercise")) }
                            .accessibilityIdentifier("catalog.custom")
                    }
                }
            }
            .navigationDestination(isPresented: $customOpen) {
                CustomExerciseForm(name: query, primary: muscles.first ?? .chest) { definition in
                    if store.addExercise(id: definition.id) { dismiss() }
                }
            }
            .modifier(TrainingKeyboardToolbar())
        }
    }

    private var searchField: some View {
        HStack(spacing: Theme.Space.s) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.inkSecondary)
                .accessibilityHidden(true)
            TextField(text: $query) { Text(verbatim: L("Name or equipment label")) }
                .font(Theme.Fonts.body)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .accessibilityIdentifier("catalog.search")
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.inkSecondary)
                        .frame(minWidth: Theme.Layout.touchTarget, minHeight: Theme.Layout.touchTarget)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: L("Clear search")))
            }
        }
        .frame(minHeight: Theme.Layout.touchTarget)
    }

    private var resultsSection: some View {
        let results: [ExerciseDefinition] = store.searchExercises(query, muscles: muscles)
        return Section {
            if results.isEmpty {
                Text(verbatim: L("No matching exercises"))
                    .font(Theme.Fonts.callout)
                    .foregroundStyle(Theme.inkSecondary)
            }
            ForEach(results) { definition in
                row(definition)
            }
        }
    }

    // Only a custom exercise that no workout uses can be deleted; a workout naming a missing exercise is unreadable.
    @ViewBuilder
    private func row(_ definition: ExerciseDefinition) -> some View {
        let custom = store.isCustomExercise(id: definition.id)
        let select = { if store.addExercise(id: definition.id) { dismiss() } }
        let item = CatalogRowLabel(definition: definition, custom: custom)
            .contentShape(Rectangle())
            .onTapGesture(perform: select)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, select)
            .accessibilityIdentifier("catalog.exercise." + definition.id)
        if custom && !store.isExerciseInUse(id: definition.id) {
            item.swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button(role: .destructive) {
                    store.deleteCustomExercise(id: definition.id)
                } label: {
                    Label { Text(verbatim: L("Delete")) } icon: { Image(systemName: "trash") }
                }
                .tint(Theme.danger)
            }
        } else {
            item
        }
    }

}

/// One exercise in the picker: its name in the interface language and in the other language, its primary muscle,
/// and whether the lifter created it.
private struct CatalogRowLabel: View {
    let definition: ExerciseDefinition
    let custom: Bool

    private var title: String {
        definition.name(language: AppLanguage.resolvedCode)
    }

    private var other: String {
        definition.name(language: AppLanguage.resolvedCode == "en" ? "zh-Hans" : "en")
    }

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            names
            Spacer(minLength: Theme.Space.s)
            pills
        }
        .contentShape(Rectangle())
        .frame(minHeight: Theme.Layout.touchTarget)
    }

    private var names: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs / 2) {
            Text(verbatim: title)
                .font(Theme.Fonts.body.weight(.medium))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if title != other {
                Text(verbatim: other)
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var pills: some View {
        VStack(alignment: .trailing, spacing: Theme.Space.xs) {
            Pill(TrainingLabels.muscle(definition.primaryMuscle), tint: Theme.inkSecondary)
            if custom {
                Pill(L("Custom"))
            }
        }
    }
}

/// Creates a custom exercise from a name, a primary muscle and a weight convention.
private struct CustomExerciseForm: View {
    @EnvironmentObject private var store: WorkoutStore
    @State var name: String
    @State var primary: Muscle
    @State private var convention = WeightConvention.externalLoad
    let choose: (ExerciseDefinition) -> Void

    var body: some View {
        Form {
            TextField(text: $name) { Text(verbatim: L("Exercise name")) }
                .accessibilityIdentifier("catalog.custom.name")
                .listRowBackground(Theme.surface)
            Picker(selection: $primary) { ForEach(Muscle.allCases, id: \.self) { value in
                Text(verbatim: TrainingLabels.muscle(value)).tag(value)
            } } label: { Text(verbatim: L("Primary muscle")) }
            .listRowBackground(Theme.surface)
            Picker(selection: $convention) { ForEach(WeightConvention.allCases, id: \.self) { value in
                Text(verbatim: TrainingLabels.convention(value)).tag(value)
            } } label: { Text(verbatim: L("Weight convention")) }
            .listRowBackground(Theme.surface)
        }
        .foregroundStyle(Theme.ink)
        .scrollContentBackground(.hidden)
        .background(Theme.canvas)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(Text(verbatim: L("Custom exercise")))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    if let definition = store.addCustomExercise(name: name, primaryMuscle: primary, convention: convention) {
                        choose(definition)
                    }
                } label: { Text(verbatim: L("Add")) }
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("catalog.custom.add")
            }
        }
    }
}

/// The set a `SetEntrySheet` edits: the working set, whose values save as they change, or a completed set,
/// whose correction saves when it is confirmed.
enum SetEntryTarget: Equatable {
    case working
    case recorded(SetReference)
}

/// The weight or repetitions editor of the working set or of a completed set. It never changes the phase.
struct SetEntrySheet: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    let field: SetEntryField
    let definition: ExerciseDefinition
    let target: SetEntryTarget
    @AppStorage(WeightUnit.preferenceKey) private var unit: WeightUnit = .kg
    @State private var draftKg: Double?
    @State private var typed: String?

    // A formatted value is a preview. Only explicit edits replace the exact load.
    private var input: String {
        get { typed ?? draftKg.map(unit.number) ?? "" }
        nonmutating set { typed = newValue }
    }

    private var inputKg: Double? {
        typed == nil ? draftKg : Double(normalizedInput).map(unit.kilograms)
    }

    private var unitSelection: Binding<WeightUnit> {
        Binding(get: { unit }, set: { next in
            guard next != unit else { return }
            draftKg = inputKg
            typed = nil
            unit = next
        })
    }

    @State private var manualReps: Bool
    private static let reps = [6, 8, 10, 12, 14, 16, 18]

    /// One quick-adjust step of the weight.
    private struct WeightStep: Identifiable {
        let id: String
        let amount: Double
    }

    private static let steps: [WeightStep] = [
        WeightStep(id: "minus1", amount: -1),
        WeightStep(id: "minus0_5", amount: -0.5),
        WeightStep(id: "plus0_5", amount: 0.5),
        WeightStep(id: "plus1", amount: 1),
        WeightStep(id: "minus5", amount: -5),
        WeightStep(id: "minus2_5", amount: -2.5),
        WeightStep(id: "plus2_5", amount: 2.5),
        WeightStep(id: "plus5", amount: 5)
    ]

    init(field: SetEntryField, initial: WorkoutSet, definition: ExerciseDefinition, target: SetEntryTarget = .working) {
        self.field = field
        self.definition = definition
        self.target = target
        _draftKg = State(initialValue: initial.weightKg)
        _typed = State(initialValue: field == .reps ? String(initial.reps) : nil)
        _manualReps = State(initialValue: field == .reps && !Self.reps.contains(initial.reps))
    }

    private var normalizedInput: String {
        input.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: "−", with: "-")
            .replacingOccurrences(of: "－", with: "-")
    }

    // A completed set keeps a result: its weight can be empty only for a bodyweight exercise.
    private var valid: Bool {
        if field == .reps { return Int(normalizedInput).map { $0 > 0 } ?? false }
        if normalizedInput.isEmpty { return target == .working || definition.convention == .bodyweight }
        let magnitude = normalizedInput.hasPrefix("-") ? normalizedInput.dropFirst() : normalizedInput[...]
        guard magnitude.allSatisfy({ $0.isNumber || $0 == "." }), let kg = Double(normalizedInput) else { return false }
        return kg.isFinite
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                Card(spacing: Theme.Space.l) {
                    sections
                }
                .frame(maxWidth: Theme.Layout.readingWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(Theme.Space.l)
            }
            .foregroundStyle(Theme.ink)
            .background(Theme.canvas)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(Text(verbatim: title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        if persistValidInput() { dismiss() }
                    } label: { Text(verbatim: L("Done")) }
                    .disabled(!valid)
                    .accessibilityIdentifier("training.entry.done")
                }
            }
            .modifier(TrainingKeyboardToolbar())
        }
    }

    private var title: String {
        switch (target, field) {
        case (.working, .weight): return L("Weight")
        case (.working, .reps): return L("Reps")
        case (.recorded, .weight): return L("Correct weight")
        case (.recorded, .reps): return L("Correct reps")
        }
    }

    @ViewBuilder
    private var sections: some View {
        if field == .reps {
            repChoices
        }
        if field == .weight || manualReps {
            entryField
        }
        if field == .weight {
            quickAdjust
            frequentWeights
        }
    }

    // MARK: Repetitions

    private var repChoices: some View {
        FlowLayout {
            ForEach(Self.reps, id: \.self) { value in
                Chip(title: String(value), selected: !manualReps && Int(input) == value) {
                    if save(reps: value) { dismiss() }
                }
                .accessibilityIdentifier("training.reps." + String(value))
            }
            Chip(title: L("Custom reps"), selected: manualReps, symbol: "pencil") {
                manualReps = true
                focused = true
            }
            .accessibilityIdentifier("training.reps.custom")
        }
    }

    // MARK: Typed value

    // The field's value stays exactly what was typed, including a trailing separator, until it is replaced.
    private var entryField: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            if field == .weight {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Theme.Space.s) {
                        convention.fixedSize()
                        unitPicker.frame(width: Theme.Layout.weightUnitWidth)
                    }
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        convention
                        unitPicker
                    }
                }
            }
            HStack(spacing: Theme.Space.s) {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                    textField
                    if field == .weight {
                        Text(verbatim: unit.rawValue)
                            .font(Theme.Fonts.callout)
                            .foregroundStyle(Theme.inkSecondary)
                    }
                }
                .inputWell()
                if field == .weight { signButton }
            }
            if !valid {
                Text(verbatim: field == .weight ? (unit == .kg ? L("Enter a weight in kg.") : L("Enter a weight in lb.")) : L("Enter a positive whole number."))
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.inkSecondary)
            }
        }
    }

    private var convention: some View {
        Text(verbatim: TrainingLabels.convention(definition.convention))
            .font(Theme.Fonts.callout)
            .foregroundStyle(Theme.inkSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var unitPicker: some View {
        SegmentedChoice(WeightUnit.allCases, selection: unitSelection,
                        identifier: { "training.unit." + $0.rawValue }, label: { $0.rawValue },
                        accessibilityName: { $0.title })
            .disabled(!valid && !normalizedInput.isEmpty)
    }

    private var signButton: some View {
        Button {
            let value = normalizedInput
            if value.hasPrefix("-") {
                input = String(value.dropFirst())
            } else {
                input = "-" + value
            }
            focused = true
        } label: {
            Text(verbatim: "±")
                .font(Theme.Fonts.calloutStrong)
                .frame(minWidth: Theme.Space.l)
        }
        .buttonStyle(.boSecondary)
        .accessibilityLabel(Text(verbatim: L("Change weight sign")))
        .accessibilityIdentifier("training.weight.sign")
    }

    private var textField: some View {
        TextField(text: Binding(get: { input }, set: { input = $0 })) { Text(verbatim: field == .weight ? L("Weight") : L("Reps")) }
            .keyboardType(field == .weight ? .decimalPad : .numberPad)
            .textFieldStyle(.plain)
            .font(Theme.Fonts.title2)
            .monospacedDigit()
            .focused($focused)
            .accessibilityLabel(Text(verbatim: field == .weight ? unit.axis : L("Reps")))
            .accessibilityIdentifier(field == .weight ? "training.weight.input" : "training.reps.input")
            .onAppear {
                if field == .reps && manualReps { focused = true }
            }
            .onChange(of: typed) { _, text in
                // A correction saves once, when it is confirmed; the working set follows every valid entry.
                if target == .working && text != nil { persistValidInput() }
            }
    }

    // MARK: Weight steps

    private var quickAdjust: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Eyebrow(L("Quick adjust"))
            FlowLayout {
                ForEach(Self.steps) { step in
                    stepButton(step)
                }
            }
        }
    }

    private func stepButton(_ step: WeightStep) -> some View {
        let magnitude = abs(step.amount).formatted(.number.locale(AppLanguage.locale))
        let sign: String = step.amount < 0 ? "\u{2212}" : "+"
        let format = step.amount < 0 ? L("Decrease by %1$@ %2$@") : L("Increase by %1$@ %2$@")
        return Button {
            apply(step.amount)
        } label: {
            Text(verbatim: sign + magnitude)
                .monospacedDigit()
        }
        .buttonStyle(.boSecondary)
        .disabled(!valid)
        .accessibilityLabel(Text(verbatim: String(format: format, magnitude, unit.rawValue)))
        .accessibilityIdentifier("training.weight.step." + step.id)
    }

    // Apply the step to the typed value, using zero for an empty field.
    // The field's change handler saves the result like typed input.
    private func apply(_ amount: Double) {
        let raw = normalizedInput.isEmpty ? "0" : normalizedInput
        if let current = Decimal(string: raw, locale: Locale(identifier: "en_US_POSIX")) {
            let stepped = current + Decimal(amount)
            if !stepped.isNaN {
                var next = stepped
                input = NSDecimalString(&next, AppLanguage.locale)
                return
            }
        }
        // The field also accepts finite Double values outside Decimal's exponent range.
        if let current = Double(raw) { input = (current + amount).formatted(.number.locale(AppLanguage.locale).grouping(.never)) }
    }

    // MARK: Frequent weights

    @ViewBuilder
    private var frequentWeights: some View {
        let weights: [Double] = store.frequentWeights(id: definition.id)
        if !weights.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Eyebrow(L("Frequently used weights"))
                FlowLayout {
                    ForEach(weights, id: \.self) { weight in
                        Chip(title: unit.load(weight), selected: inputKg == weight) {
                            if save(weight: weight) { dismiss() }
                        }
                        .accessibilityIdentifier("training.weight.frequent.\(weight)")
                    }
                }
            }
        }
    }

    @discardableResult private func persistValidInput() -> Bool {
        guard valid else { return false }
        if field == .reps, let reps = Int(normalizedInput) {
            return save(reps: reps)
        }
        return save(weight: inputKg)
    }

    private var savedSet: WorkoutSet? {
        switch target {
        case .working: return store.active?.currentExercise?.currentSet
        case .recorded(let reference): return store.recordedSet(reference)
        }
    }

    private func save(reps: Int) -> Bool {
        if savedSet?.reps == reps { return true }
        switch target {
        case .working: return store.setReps(reps)
        case .recorded(let reference): return store.correctReps(reps, of: reference)
        }
    }

    private func save(weight: Double?) -> Bool {
        if let saved = savedSet, saved.weightKg == weight { return true }
        switch target {
        case .working: return store.setWeight(weight)
        case .recorded(let reference): return store.correctWeight(weight, of: reference)
        }
    }
}
