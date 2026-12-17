import Charts
import SwiftUI

enum InsightsRange: Int, CaseIterable {
    case week = 0, seven = 7, thirty = 30, ninety = 90

    var identifier: String { self == .week ? "dashboard.range.week" : "dashboard.range.\(rawValue)" }
    var title: String {
        self == .week ? L("This week") : String(format: L("%lld days"), Int64(rawValue))
    }
}

/// Insights: how regularly the lifter trains in a range of days, whether each lift is moving, and the workout
/// behind a selected point.
struct DashboardScreen: View {
    @EnvironmentObject private var store: WorkoutStore
    @Binding var range: InsightsRange
    @State private var reportDate = Date.now
    @Environment(\.scenePhase) private var scenePhase
    @State private var exerciseID: String?
    @State private var selectedID: UUID?
    @State private var showAllPoints = false

    var body: some View {
        NavigationStack {
            PageScaffold(title: L("Insights")) { layout in
                page(layout)
            }
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { reportDate = .now }
            .onChange(of: range) { _, _ in reportDate = .now }
            .onChange(of: scenePhase) { _, phase in if phase == .active { reportDate = .now } }
            .onReceive(store.finishedWorkoutsDidChange) { reportDate = .now }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                reportDate = .now
            }
        }
    }

    @ViewBuilder
    private func page(_ layout: PageLayout) -> some View {
        rangeControl
        if range == .week {
            let weekly = store.weeklyInsights(now: reportDate)
            results(weekly.summary, activity: weekly.activity, records: weekly.records, layout: layout)
        } else {
            results(store.summary(days: range.rawValue, now: reportDate),
                    activity: store.dailyActivity(days: range.rawValue, now: reportDate), layout: layout)
        }
    }

    private var rangeControl: some View {
        SegmentedChoice(
            InsightsRange.allCases, selection: $range,
            identifier: { $0.identifier }, label: { $0.title }
        )
    }

    @ViewBuilder
    private func results(_ summary: WorkoutSummary, activity: [DayActivity], records: [WeeklyWidgetRecord] = [], layout: PageLayout) -> some View {
        if summary.sessions.isEmpty {
            EmptyState(systemImage: "chart.xyaxis.line", title: L("No workouts in this period"),
                       message: L("Finish a workout or choose a longer date range."))
        } else {
            columns(summary, activity: activity, records: records, layout: layout)
        }
    }

    private func columns(_ summary: WorkoutSummary, activity: [DayActivity], records: [WeeklyWidgetRecord], layout: PageLayout) -> some View {
        let options: [String] = exerciseOptions(summary.sessions)
        let chosen: String? = chosenExercise(options)
        let selected: WorkoutSession? = summary.sessions.first { $0.id == selectedID } ?? summary.sessions.first
        let sideWidth: CGFloat? = layout.twoColumns
            ? min(420, (layout.size.width - 2 * layout.margin) * 0.41)
            : nil
        return Columns(wide: layout.twoColumns) {
            evidence(summary, activity: activity, records: records, chosen: chosen, options: options, selectedSessionID: selected?.id)
            if let selected {
                workoutColumn(summary.sessions, selected: selected)
                    .frame(width: sideWidth)
            }
        }
    }

    private func evidence(_ summary: WorkoutSummary, activity: [DayActivity], records: [WeeklyWidgetRecord], chosen: String?, options: [String],
                          selectedSessionID: UUID?) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            InsightsTotalsCard(summary: summary)
            if !records.isEmpty { WeeklyWeightRecordsCard(records: records) }
            TrainingDaysCard(activity: activity)
            if let chosen {
                ExerciseTrendCard(
                    exerciseID: chosen,
                    options: options,
                    workouts: summary.sessions,
                    sessionID: selectedSessionID,
                    showAll: $showAllPoints,
                    onChooseExercise: { option in chooseExercise(option, in: summary.sessions) },
                    onSelect: { id in selectedID = id }
                )
            }
            PhaseTimeCard(timing: summary.timing)
            MuscleSetsCard(setsByMuscle: summary.setsByMuscle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func workoutColumn(_ sessions: [WorkoutSession], selected: WorkoutSession) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            workoutMenu(sessions)
            WorkoutDetails(session: selected)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("dashboard.detail")
        }
    }

    private func workoutMenu(_ sessions: [WorkoutSession]) -> some View {
        Menu {
            ForEach(sessions) { session in
                Button {
                    selectedID = session.id
                } label: {
                    Text(verbatim: displayDate(session.startedAt) + " · " + muscleTitle(session))
                }
            }
        } label: {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: "calendar")
                    .accessibilityHidden(true)
                Text(verbatim: L("Selected workout"))
                    .font(Theme.Fonts.title3)
                Image(systemName: "chevron.down")
                    .font(Theme.Fonts.caption)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: Theme.Layout.touchTarget)
        }
    }

    private func chosenExercise(_ options: [String]) -> String? {
        if let exerciseID, options.contains(exerciseID) { return exerciseID }
        return options.first
    }

    private func chooseExercise(_ option: String, in workouts: [WorkoutSession]) {
        exerciseID = option
        showAllPoints = false
        selectedID = store.trend(exerciseID: option, in: workouts).max { $0.date < $1.date }?.sessionID
    }

    private func exerciseOptions(_ sessions: [WorkoutSession]) -> [String] {
        var seen = Set<String>()
        return sessions.flatMap(\.exercises).compactMap { exercise in
            guard exercise.sets.contains(where: { $0.status == .completed }),
                  seen.insert(exercise.exerciseID).inserted else { return nil }
            return exercise.exerciseID
        }
    }
}

// MARK: - Cards

/// The totals of the range: workouts, completed sets and total time.
private struct InsightsTotalsCard: View {
    let summary: WorkoutSummary

    private var items: [StatGroup.Item] {
        [
            StatGroup.Item(id: "workouts", label: L("Workouts"), value: String(summary.sessions.count)),
            StatGroup.Item(id: "sets", label: L("Completed sets"), value: String(summary.completedSetCount)),
            StatGroup.Item(id: "time", label: L("Total time"), value: TrainingClock.text(summary.timing.elapsed))
        ]
    }

    var body: some View {
        Card {
            CardTitle(L("Training overview"))
            StatGroup(items)
        }
    }
}

private struct WeeklyWeightRecordsCard: View {
    @Environment(\.weightUnit) private var unit
    let records: [WeeklyWidgetRecord]

    var body: some View {
        Card(tint: Theme.ember) {
            CardTitle(L("Weight records this week"))
            ForEach(records, id: \.exerciseID) { record in
                let name = record.name(language: AppLanguage.resolvedCode)
                let previous = unit.number(record.previousKg)
                let current = unit.number(record.weightKg)
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Text(verbatim: name).font(Theme.Fonts.bodyStrong)
                    Text(verbatim: "\(previous) → \(current) \(unit.rawValue)")
                        .font(Theme.Fonts.calloutStrong).monospacedDigit()
                    Text(verbatim: displayDate(record.achievedAt))
                        .font(Theme.Fonts.footnote).foregroundStyle(Theme.inkSecondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: String(format: unit.comparison, name, previous, current)))
                .accessibilityValue(Text(verbatim: displayDate(record.achievedAt)))
                .accessibilityAddTraits(.isStaticText)
                .accessibilityIdentifier("dashboard.week.record." + record.exerciseID)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dashboard.week.records")
    }
}

/// The completed sets of each calendar day of the range, and the number of days with a workout.
private struct TrainingDaysCard: View {
    let activity: [DayActivity]

    var body: some View {
        content(activity)
    }

    private func content(_ activity: [DayActivity]) -> some View {
        Card {
            CardTitle(L("Training days"))
            Text(verbatim: countLine(activity))
                .font(Theme.Fonts.footnote)
                .foregroundStyle(Theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            DayBars(activity: activity)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dashboard.days")
    }

    private func countLine(_ activity: [DayActivity]) -> String {
        let trained: Int = activity.filter { $0.workouts > 0 }.count
        return String(format: L("Training days in this period: %lld"), Int64(trained))
    }
}

/// One bar per day, its height the completed sets of the workouts that started that day.
private struct DayBars: View {
    let activity: [DayActivity]

    var body: some View {
        Chart(activity) { day in
            bar(day)
        }
        .chartYAxisLabel(L("Completed sets per day"))
        .frame(height: 120)
    }

    private func bar(_ day: DayActivity) -> some ChartContent {
        BarMark(
            x: .value(L("Date"), day.day, unit: .day),
            y: .value(L("Completed sets"), day.completedSets)
        )
        .foregroundStyle(Theme.jade)
        .accessibilityLabel(displayDate(day.day, includeTime: false))
        .accessibilityValue(setCountText(day.completedSets))
    }
}

/// The change of a trend from its first point to its last, in words.
private struct TrendChange {
    /// 1 for an increase, -1 for a decrease, 0 for no change.
    let direction: Int
    let text: String
}

/// The heaviest real set of one exercise per workout: the exercise menu, the change in words, the chart and the
/// points, each of which selects its workout.
private struct ExerciseTrendCard: View {
    @Environment(\.weightUnit) private var unit
    @EnvironmentObject private var store: WorkoutStore
    let exerciseID: String
    let options: [String]
    let workouts: [WorkoutSession]
    let sessionID: UUID?
    @Binding var showAll: Bool
    let onChooseExercise: (String) -> Void
    let onSelect: (UUID) -> Void

    private static let visiblePoints = 6

    var body: some View {
        card(store.trend(exerciseID: exerciseID, in: workouts))
    }

    private func card(_ points: [TrendPoint]) -> some View {
        let useReps: Bool = points.allSatisfy { $0.set.weightKg == nil }
        return Card {
            CardTitle(L("Exercise trend"))
            exerciseMenu
            Text(verbatim: useReps ? L("Highest-rep set per workout") : L("Heaviest set per workout"))
                .font(Theme.Fonts.footnote)
                .foregroundStyle(Theme.inkSecondary)
            changeLine(change(points, useReps: useReps))
            TrendChart(points: points, useReps: useReps, sessionID: sessionID, onSelect: onSelect)
            pointList(points)
        }
    }

    private var exerciseMenu: some View {
        Menu {
            ForEach(options, id: \.self) { option in
                Button {
                    onChooseExercise(option)
                } label: {
                    Text(verbatim: name(option))
                }
            }
        } label: {
            HStack(spacing: Theme.Space.s) {
                Text(verbatim: name(exerciseID))
                    .font(Theme.Fonts.calloutStrong)
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                Image(systemName: "chevron.up.chevron.down")
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.inkSecondary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: Theme.Layout.touchTarget - 2 * Theme.Space.s)
            .padding(.horizontal, Theme.Space.xs)
            .inputWell(padding: Theme.Space.s)
        }
    }

    private func name(_ id: String) -> String {
        store.definition(id: id)?.name(language: AppLanguage.resolvedCode) ?? id
    }

    // MARK: Change

    private func change(_ points: [TrendPoint], useReps: Bool) -> TrendChange? {
        guard points.count >= 2, let first = points.first, let last = points.last else { return nil }
        let since = displayDate(first.date, includeTime: false)
        if useReps {
            let delta: Int = last.set.reps - first.set.reps
            let amount = repCountText(abs(delta))
            return describe(direction: delta.signum(), amount: amount, since: since)
        }
        let delta = last.weightChange(since: first)
        let direction: Int = delta > 0 ? 1 : (delta < 0 ? -1 : 0)
        return describe(direction: direction, amount: unit.load(abs(delta)), since: since)
    }

    private func describe(direction: Int, amount: String, since: String) -> TrendChange {
        if direction == 0 {
            return TrendChange(direction: 0, text: String(format: L("No change since %@"), since))
        }
        let signed = (direction > 0 ? "+" : "−") + amount
        return TrendChange(direction: direction, text: String(format: L("%1$@ since %2$@"), signed, since))
    }

    @ViewBuilder
    private func changeLine(_ change: TrendChange?) -> some View {
        if let change {
            if change.direction == 0 {
                Text(verbatim: change.text)
                    .font(Theme.Fonts.footnote)
                    .foregroundStyle(Theme.inkSecondary)
            } else {
                Pill(change.text,
                     systemImage: change.direction > 0 ? "arrow.up.right" : "arrow.down.right",
                     tint: change.direction > 0 ? Theme.success : Theme.inkSecondary)
            }
        }
    }

    // MARK: Points

    private func shownPoints(_ points: [TrendPoint]) -> [TrendPoint] {
        let recent: [TrendPoint] = Array(points.reversed())
        return showAll ? recent : Array(recent.prefix(Self.visiblePoints))
    }

    private func pointList(_ points: [TrendPoint]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(shownPoints(points)) { point in
                pointRow(point)
            }
            if points.count > Self.visiblePoints {
                Button {
                    showAll.toggle()
                } label: {
                    Text(verbatim: showAll ? L("Show fewer") : L("Show all"))
                }
                .buttonStyle(.boGhost)
                .accessibilityIdentifier("dashboard.trend.showAll")
            }
        }
    }

    private func pointRow(_ point: TrendPoint) -> some View {
        let selected: Bool = point.sessionID == sessionID
        return Button {
            onSelect(point.sessionID)
        } label: {
            TrendPointRow(point: point, selected: selected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// One point of a trend as a row: the date, the set and its difficulty, with a checkmark when selected.
private struct TrendPointRow: View {
    @Environment(\.weightUnit) private var unit
    let point: TrendPoint
    let selected: Bool

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            Image(systemName: "checkmark")
                .font(Theme.Fonts.caption.weight(.bold))
                .foregroundStyle(Theme.jade)
                .opacity(selected ? 1 : 0)
                .accessibilityHidden(true)
            Text(verbatim: displayDate(point.date, includeTime: false))
                .font(selected ? Theme.Fonts.calloutStrong : Theme.Fonts.callout)
                .foregroundStyle(Theme.ink)
            Spacer(minLength: Theme.Space.s)
            VStack(alignment: .trailing, spacing: 0) {
                Text(verbatim: unit.result(point.set))
                    .font(Theme.Fonts.calloutStrong)
                    .foregroundStyle(Theme.ink)
                    .monospacedDigit()
                Text(verbatim: TrainingLabels.difficulty(point.set.difficulty))
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.inkSecondary)
            }
        }
        .frame(minHeight: Theme.Layout.touchTarget)
        .contentShape(Rectangle())
    }
}

/// The trend drawn as a line of points, with a rule at the selected workout. Selecting near a point selects it.
private struct TrendChart: View {
    @Environment(\.weightUnit) private var unit
    let points: [TrendPoint]
    let useReps: Bool
    let sessionID: UUID?
    let onSelect: (UUID) -> Void

    private var axis: String {
        useReps ? L("Reps") : unit.axis
    }

    private var selectedDate: Date? {
        points.first { $0.sessionID == sessionID }?.date
    }

    var body: some View {
        chart
            .chartYAxisLabel(axis)
            .chartXSelection(value: selection)
            .frame(height: 180)
    }

    private var chart: some View {
        Chart {
            if let date = selectedDate {
                RuleMark(x: .value(L("Date"), date))
                    .foregroundStyle(Theme.hairline)
            }
            ForEach(points) { point in
                marks(point)
            }
        }
    }

    @ChartContentBuilder
    private func marks(_ point: TrendPoint) -> some ChartContent {
        LineMark(x: .value(L("Date"), point.date), y: .value(axis, amount(point)))
            .foregroundStyle(Theme.jade)
        PointMark(x: .value(L("Date"), point.date), y: .value(axis, amount(point)))
            .symbolSize(point.sessionID == sessionID ? 100 : 40)
            .foregroundStyle(point.sessionID == sessionID ? Theme.ink : Theme.jade)
            .accessibilityLabel(displayDate(point.date))
            .accessibilityValue(pointDescription(point))
    }

    private func amount(_ point: TrendPoint) -> Double {
        useReps ? Double(point.set.reps) : unit.value(forKg: point.set.weightKg ?? 0)
    }

    private func pointDescription(_ point: TrendPoint) -> String {
        unit.result(point.set) + ", " + TrainingLabels.difficulty(point.set.difficulty)
    }

    private var selection: Binding<Date?> {
        Binding<Date?>(
            get: { selectedDate },
            set: { date in
                guard let date, let nearest = nearestPoint(to: date) else { return }
                onSelect(nearest.sessionID)
            }
        )
    }

    private func nearestPoint(to date: Date) -> TrendPoint? {
        points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
    }
}

/// The time of the range divided into exertion, rest and preparation.
private struct PhaseTimeCard: View {
    let timing: WorkoutTiming

    var body: some View {
        Card {
            CardTitle(L("Time by phase"))
            TimeSplit(timing: timing)
        }
    }
}

/// The completed sets of one muscle group.
private struct MuscleCount: Identifiable {
    let muscle: Muscle
    let count: Int
    var id: Muscle { muscle }
}

/// The completed sets of each primary muscle group, as a count and a meter against the largest.
private struct MuscleSetsCard: View {
    let setsByMuscle: [Muscle: Int]

    private var rows: [MuscleCount] {
        setsByMuscle.map { MuscleCount(muscle: $0.key, count: $0.value) }.sorted { lhs, rhs in
            lhs.count == rhs.count ? lhs.muscle.rawValue < rhs.muscle.rawValue : lhs.count > rhs.count
        }
    }

    var body: some View {
        content(rows)
    }

    @ViewBuilder
    private func content(_ rows: [MuscleCount]) -> some View {
        if !rows.isEmpty {
            Card {
                CardTitle(L("Sets by muscle group"))
                ForEach(rows) { row in
                    muscleRow(row, top: rows.first?.count ?? 1)
                }
            }
        }
    }

    private func muscleRow(_ row: MuscleCount, top: Int) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            HStack(spacing: Theme.Space.s) {
                Text(verbatim: TrainingLabels.muscle(row.muscle))
                Spacer(minLength: Theme.Space.s)
                Text(verbatim: String(row.count))
                    .monospacedDigit()
            }
            .font(Theme.Fonts.callout)
            .foregroundStyle(Theme.ink)
            MeterBar(value: Double(row.count) / Double(max(1, top)))
        }
        .accessibilityElement(children: .combine)
    }
}
