import SwiftUI

/// The Train tab before a workout: today's muscles with their reason, the combinations, the pre-workout reflection
/// and the current week, with Start workout as the one primary action.
struct TrainingSetupView: View {
    @EnvironmentObject private var store: WorkoutStore
    @State private var choosingMuscles = false

    private let defaults: [[Muscle]] = [[.chest, .triceps], [.back, .biceps], [.legs], [.shoulders]]

    private var pre: Binding<PreWorkout> {
        Binding<PreWorkout>(get: { store.pre }, set: { (value: PreWorkout) in
            _ = store.setPre(value)
        })
    }

    /// The muscles the workout will train: the explicit choice, or else the suggestion.
    private var effective: [Muscle]? {
        let chosen: [Muscle] = store.pre.muscles
        if !chosen.isEmpty { return chosen }
        return store.suggestedCombination()?.muscles
    }

    var body: some View {
        PageScaffold(title: L("Training"), subtitle: longDateLine(Date()),
                     content: { (layout: PageLayout) in page(layout) },
                     action: { (_: PageLayout) in startAction })
            .navigationTitle(Text(verbatim: L("Training")))
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $choosingMuscles) {
                TrainingMusclePicker()
            }
    }

    private func page(_ layout: PageLayout) -> some View {
        let sideWidth: CGFloat? = layout.twoColumns ? 320 : nil
        return Columns(wide: layout.twoColumns, spacing: Theme.Space.xl) {
            mainColumn
            sideColumn
                .frame(width: sideWidth)
        }
    }

    private var mainColumn: some View {
        let suggestion: CombinationSuggestion? = store.suggestedCombination()
        let chosen: [Muscle] = store.pre.muscles
        return VStack(alignment: .leading, spacing: Theme.Space.m) {
            TrainingSuggestionCard(suggestion: suggestion, chosen: chosen,
                                   chosenLastTrained: store.lastTrained(chosen))
            TrainingMuscleCard(combinations: combinations(suggestion), effective: effective, chosen: chosen,
                               choose: { (muscles: [Muscle]) in choose(muscles) },
                               chooseCustom: { choosingMuscles = true })
            TrainingPreForm(pre: pre)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var sideColumn: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            TrainingWeekCard(activity: store.weekActivity())
            if let last = store.sessions.first {
                TrainingLastWorkoutCard(session: last)
            }
        }
    }

    private var startAction: some View {
        PrimaryAction(title: L("Start workout"), icon: "play.fill") { start() }
            .disabled(effective == nil)
            .accessibilityIdentifier("training.start")
    }

    /// Recent combinations first, the suggestion among them, then the defaults, each set of muscles once.
    private func combinations(_ suggestion: CombinationSuggestion?) -> [[Muscle]] {
        var recent: [[Muscle]] = Array(store.recentCombinations.prefix(5))
        if let suggested = suggestion?.muscles, !recent.contains(where: { Set($0) == Set(suggested) }) {
            recent.insert(suggested, at: 0)
        }
        var seen = Set<Set<Muscle>>()
        return (recent + defaults).filter { (combination: [Muscle]) -> Bool in
            !combination.isEmpty && seen.insert(Set(combination)).inserted
        }
    }

    private func choose(_ muscles: [Muscle]) {
        var value: PreWorkout = store.pre
        value.muscles = muscles
        store.setPre(value)
    }

    // Starting with no explicit choice records the suggestion as the choice, keeping the feeling and the note.
    private func start() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        if store.pre.muscles.isEmpty {
            guard let suggestion = store.suggestedCombination() else { return }
            var value: PreWorkout = store.pre
            value.muscles = suggestion.muscles
            guard store.setPre(value) else { return }
        }
        store.startWorkout()
    }
}

/// Today's muscles and the reason for them: the suggestion in effect, the explicit choice, or a prompt to choose.
private struct TrainingSuggestionCard: View {
    let suggestion: CombinationSuggestion?
    let chosen: [Muscle]
    let chosenLastTrained: Date?

    private var suggested: Bool { chosen.isEmpty && suggestion != nil }

    private var muscles: [Muscle]? {
        if !chosen.isEmpty { return chosen }
        return suggestion?.muscles
    }

    private var lastDate: Date? {
        chosen.isEmpty ? suggestion?.lastTrained : chosenLastTrained
    }

    private var title: String {
        guard let muscles = muscles else { return L("Choose today's muscles") }
        return TrainingLabels.muscles(muscles)
    }

    private var reason: String {
        if chosen.isEmpty {
            guard let last = lastDate else {
                return L("Pick a combination below. The clock starts when you tap Start workout.")
            }
            let when: String = String(format: L("Last trained %@."), relativeDay(last))
            return joinSentences([when, L("It has rested the longest of your recent combinations.")])
        }
        guard let last = lastDate else { return L("Not trained yet.") }
        return String(format: L("Last trained %@."), relativeDay(last))
    }

    var body: some View {
        Card(tint: Theme.jade, padding: Theme.Space.l + Theme.Space.xs) {
            Eyebrow(suggested ? L("Suggested for today") : L("Today's workout"),
                    tint: suggested ? Theme.jade : Theme.inkSecondary)
            Text(verbatim: title)
                .font(Theme.Fonts.title1)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: reason)
                .font(Theme.Fonts.callout)
                .foregroundStyle(Theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let lastDate {
                Pill(displayDate(lastDate, includeTime: false), systemImage: "calendar", tint: Theme.inkSecondary)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("training.suggestion")
    }
}

/// The muscle combinations as chips, and the chip that composes a custom one.
private struct TrainingMuscleCard: View {
    let combinations: [[Muscle]]
    let effective: [Muscle]?
    let chosen: [Muscle]
    let choose: ([Muscle]) -> Void
    let chooseCustom: () -> Void

    private var customSelected: Bool {
        !chosen.isEmpty && !combinations.contains { Set($0) == Set(chosen) }
    }

    var body: some View {
        Card {
            CardTitle(L("Muscle groups"), systemImage: "figure.strengthtraining.traditional")
            FlowLayout {
                ForEach(combinations, id: \.self) { combination in
                    chip(combination)
                }
                customChip
            }
        }
    }

    private func isSelected(_ combination: [Muscle]) -> Bool {
        guard let effective = effective else { return false }
        return Set(effective) == Set(combination)
    }

    private func chip(_ combination: [Muscle]) -> some View {
        Chip(title: TrainingLabels.muscles(combination), selected: isSelected(combination)) {
            choose(combination)
        }
        .accessibilityIdentifier("training.preset." + combination.map(\.rawValue).joined(separator: "-"))
    }

    private var customChip: some View {
        Chip(title: customSelected ? TrainingLabels.muscles(chosen) : L("Custom combination"),
             selected: customSelected, symbol: "slider.horizontal.3") {
            chooseCustom()
        }
        .accessibilityIdentifier("training.customMuscles")
    }
}

/// The sheet that composes a custom combination from every muscle group.
private struct TrainingMusclePicker: View {
    @EnvironmentObject private var store: WorkoutStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(Muscle.allCases, id: \.self) { muscle in
                row(muscle)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.canvas)
            .navigationTitle(Text(verbatim: L("Muscle groups")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text(verbatim: L("Done")) }
                }
            }
        }
    }

    private func row(_ muscle: Muscle) -> some View {
        let selected: Bool = store.pre.muscles.contains(muscle)
        return Button { toggle(muscle) } label: {
            HStack {
                Text(verbatim: TrainingLabels.muscle(muscle))
                    .font(Theme.Fonts.body)
                Spacer()
                if selected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Theme.jade)
                }
            }
            .frame(minHeight: Theme.Layout.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .foregroundStyle(Theme.ink)
        .listRowBackground(Theme.surface)
    }

    private func toggle(_ muscle: Muscle) {
        var value: PreWorkout = store.pre
        if value.muscles.contains(muscle) {
            value.muscles.removeAll { $0 == muscle }
        } else {
            value.muscles.append(muscle)
        }
        store.setPre(value)
    }
}

/// The seven days of the current calendar week, marking training days and today, with the count of workouts.
private struct TrainingWeekCard: View {
    let activity: [DayActivity]

    private var days: [WeekStrip.Day] {
        var calendar: Calendar = Calendar.current
        calendar.locale = AppLanguage.locale
        return activity.map { (entry: DayActivity) -> WeekStrip.Day in
            Self.day(entry, calendar: calendar)
        }
    }

    private static func day(_ entry: DayActivity, calendar: Calendar) -> WeekStrip.Day {
        let index: Int = calendar.component(.weekday, from: entry.day) - 1
        let letters: [String] = calendar.veryShortStandaloneWeekdaySymbols
        let names: [String] = calendar.standaloneWeekdaySymbols
        let letter: String = letters.indices.contains(index) ? letters[index] : ""
        let name: String = names.indices.contains(index) ? names[index] : ""
        return WeekStrip.Day(id: entry.day, letter: letter, name: name, trained: entry.workouts > 0,
                             isToday: calendar.isDateInToday(entry.day))
    }

    private var count: Int {
        activity.reduce(0) { (sum: Int, entry: DayActivity) -> Int in sum + entry.workouts }
    }

    private var summary: String {
        count > 0 ? String(format: L("Workouts this week: %lld"), Int64(count)) : L("No workouts yet this week.")
    }

    var body: some View {
        Card {
            Eyebrow(L("This week"))
            WeekStrip(days: days)
            Text(verbatim: summary)
                .font(Theme.Fonts.callout)
                .foregroundStyle(Theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("training.week")
    }
}

/// The most recent finished workout: its muscles, date, sets and duration.
private struct TrainingLastWorkoutCard: View {
    let session: WorkoutSession

    private var detail: String {
        let elapsed: TimeInterval = session.timing(at: session.endedAt ?? Date()).elapsed
        let sets: String = setCountText(session.completedSets.count)
        return [displayDate(session.startedAt), sets, TrainingClock.text(elapsed)].joined(separator: " · ")
    }

    var body: some View {
        Card {
            Eyebrow(L("Last workout"))
            Text(verbatim: muscleTitle(session))
                .font(Theme.Fonts.title3)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: detail)
                .font(Theme.Fonts.footnote)
                .monospacedDigit()
                .foregroundStyle(Theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
