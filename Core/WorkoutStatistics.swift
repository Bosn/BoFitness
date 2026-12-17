import Foundation
#if SWIFT_PACKAGE
import BoFitWeeklyWidgetData
#endif

extension WorkoutStore {
    var recentCombinations: [[Muscle]] {
        var combinations: [[Muscle]] = []
        for session in sessions where !session.pre.muscles.isEmpty {
            let muscles = session.pre.muscles
            if !combinations.contains(where: { Set($0) == Set(muscles) }) { combinations.append(muscles) }
        }
        return combinations
    }

    func searchExercises(_ query: String, muscles: [Muscle]) -> [ExerciseDefinition] {
        let selected = Set(muscles)
        var lastUsed: [String: Date] = [:]
        for session in state.sessions + [active].compactMap({ $0 }) {
            for exercise in session.exercises {
                for set in exercise.sets where set.status == .completed {
                    if let time = set.completedAt {
                        lastUsed[exercise.exerciseID] = max(lastUsed[exercise.exerciseID] ?? .distantPast, time)
                    }
                }
            }
        }
        func rank(_ def: ExerciseDefinition) -> Int {
            let primary = selected.contains(def.primaryMuscle)
            let match = selected.isEmpty || primary || !selected.isDisjoint(with: def.secondaryMuscles)
            if match && lastUsed[def.id] != nil { return 0 }
            if primary { return 1 }
            if match { return 2 }
            return lastUsed[def.id] != nil ? 3 : 4
        }
        // Preserve catalog order within otherwise equal groups.
        return catalog.enumerated().filter { $0.element.matches(query: query) }.sorted { a, b in
            let lhs = rank(a.element), rhs = rank(b.element)
            if lhs != rhs { return lhs < rhs }
            let left = lastUsed[a.element.id] ?? .distantPast, right = lastUsed[b.element.id] ?? .distantPast
            if left != right { return left > right }
            return a.offset < b.offset
        }.map(\.element)
    }

    private func results(_ session: WorkoutSession, for id: String) -> [WorkoutSet] {
        session.exercises.filter { $0.exerciseID == id }.flatMap(\.sets).filter { $0.status == .completed }
    }

    private var priorWorkouts: [WorkoutSession] {
        guard let active else { return sessions }
        return sessions.filter { ($0.endedAt ?? $0.startedAt) <= active.startedAt }
    }

    func previousFirstSet(id: String) -> WorkoutSet? {
        for session in priorWorkouts {
            if let first = results(session, for: id).first { return first }
        }
        return nil
    }

    func frequentWeights(id: String) -> [Double] {
        var use: [Double: (count: Int, last: Date)] = [:]
        for session in state.sessions + [active].compactMap({ $0 }) {
            for set in results(session, for: id) {
                guard let weight = set.weightKg, let date = set.completedAt else { continue }
                let previous = use[weight] ?? (0, .distantPast)
                use[weight] = (previous.count + 1, max(date, previous.last))
            }
        }
        return use.keys.sorted {
            let left = use[$0]!, right = use[$1]!
            if left.count != right.count { return left.count > right.count }
            if left.last != right.last { return left.last > right.last }
            return $0 < $1
        }.prefix(5).map { $0 }
    }

    private func heaviest(_ sets: [WorkoutSet]) -> WorkoutSet? {
        sets.filter { $0.weightKg != nil }.max {
            if $0.weightKg != $1.weightKg { return ($0.weightKg ?? 0) < ($1.weightKg ?? 0) }
            if $0.reps != $1.reps { return $0.reps < $1.reps }
            return ($0.completedAt ?? .distantPast) < ($1.completedAt ?? .distantPast)
        }
    }

    private func mostReps(_ sets: [WorkoutSet]) -> WorkoutSet? {
        sets.max {
            if $0.reps != $1.reps { return $0.reps < $1.reps }
            if $0.weightKg != $1.weightKg {
                guard let left = $0.weightKg else { return true }
                guard let right = $1.weightKg else { return false }
                return left < right
            }
            return ($0.completedAt ?? .distantPast) < ($1.completedAt ?? .distantPast)
        }
    }

    func exerciseHistory(id: String) -> ExerciseHistory? {
        let workingSets = priorWorkouts.map { results($0, for: id).filter { !$0.isWarmup } }
        guard let previous = workingSets.first(where: { !$0.isEmpty }).flatMap(performance),
              let allTime = performance(workingSets.flatMap { $0 }) else { return nil }
        return ExerciseHistory(previous: previous, allTime: allTime)
    }

    private func performance(_ sets: [WorkoutSet]) -> ExercisePerformance? {
        guard let highest = mostReps(sets) else { return nil }
        return ExercisePerformance(heaviest: heaviest(sets), highestReps: highest)
    }

    /// The resting set has just been saved. Earlier working sets in this workout
    /// count too, even when this is the movement's first workout.
    func breaksWeightRecord(_ set: WorkoutSet, exerciseID: String) -> Bool {
        guard !set.isWarmup, let kg = set.weightKg else { return false }
        return workingMaximum(exerciseID: exerciseID, excluding: set.id).map { kg > $0 } ?? false
    }

    func workingMaximum(exerciseID: String, excluding setID: UUID?) -> Double? {
        guard let active else { return nil }
        let history = state.sessions.lazy.filter { ($0.endedAt ?? $0.startedAt) <= active.startedAt }
        return (history + [active]).lazy.flatMap { self.results($0, for: exerciseID) }
            .filter { !$0.isWarmup && $0.id != setID }
            .compactMap(\.weightKg).max()
    }

    private func sessions(inLast days: Int, ending now: Date, calendar: Calendar) -> [WorkoutSession] {
        guard days >= 1 else { return [] }
        let startOfToday = calendar.startOfDay(for: now)
        guard let first = calendar.date(byAdding: .day, value: 1 - days, to: startOfToday) else { return [] }
        let start = calendar.startOfDay(for: first)
        return sessions.filter { $0.startedAt >= start && $0.startedAt <= now }
    }

    func summary(days: Int, now: Date = Date(), calendar: Calendar = .current) -> WorkoutSummary {
        summarize(sessions(inLast: days, ending: now, calendar: calendar), at: now)
    }

    func weeklyInsights(now: Date = Date(), timeZone: TimeZone = .current) -> (summary: WorkoutSummary, activity: [DayActivity], records: [WeeklyWidgetRecord]) {
        let week = WeeklyWidgetData.week(containing: now, in: timeZone)
        let workouts = sessions.filter { session in
            guard let finish = session.endedAt else { return false }
            return session.startedAt >= week.start && session.startedAt < week.end && finish <= now
        }
        let records = weeklyWidgetData(now: now).summary(at: now, timeZone: timeZone).records
        return (summarize(workouts, at: now),
                activity(from: week.start, count: 7, calendar: week.calendar, workouts: workouts),
                records)
    }

    private func summarize(_ workouts: [WorkoutSession], at now: Date) -> WorkoutSummary {
        var total = WorkoutTiming(), counts: [Muscle: Int] = [:]
        for session in workouts {
            total.add(session.timing(at: now))
            for exercise in session.exercises {
                guard let muscle = definition(id: exercise.exerciseID)?.primaryMuscle else { continue }
                let count = exercise.sets.filter { $0.status == .completed }.count
                if count > 0 { counts[muscle, default: 0] += count }
            }
        }
        return WorkoutSummary(sessions: workouts, timing: total,
                              completedSetCount: counts.values.reduce(0, +), setsByMuscle: counts)
    }

    func lastTrained(_ muscles: [Muscle]) -> Date? {
        guard !muscles.isEmpty else { return nil }
        let wanted = Set(muscles)
        return state.sessions.filter { Set($0.pre.muscles) == wanted }.map(\.startedAt).max()
    }

    // Recent workouts are those that started on one of the last 42 calendar days, today included.
    func suggestedCombination(now: Date = Date(), calendar: Calendar = .current) -> CombinationSuggestion? {
        let today = calendar.startOfDay(for: now)
        guard let first = calendar.date(byAdding: .day, value: -41, to: today),
              let next = calendar.date(byAdding: .day, value: 1, to: today) else { return nil }
        let windowStart = calendar.startOfDay(for: first), windowEnd = calendar.startOfDay(for: next)
        var groups: [Set<Muscle>: (count: Int, latest: WorkoutSession)] = [:]
        for session in sessions where !session.pre.muscles.isEmpty {
            guard session.startedAt >= windowStart, session.startedAt < windowEnd else { continue }
            let key = Set(session.pre.muscles)
            if let entry = groups[key] {
                let latest = session.startedAt > entry.latest.startedAt ? session : entry.latest
                groups[key] = (entry.count + 1, latest)
            } else {
                groups[key] = (1, session)
            }
        }
        let repeated = groups.values.filter { $0.count >= 2 }
        let candidates = repeated.isEmpty ? Array(groups.values) : repeated
        let pick = candidates.min { a, b in
            if a.latest.startedAt != b.latest.startedAt { return a.latest.startedAt < b.latest.startedAt }
            return Self.identifiers(a.latest.pre.muscles).lexicographicallyPrecedes(Self.identifiers(b.latest.pre.muscles))
        }
        guard let pick else { return nil }
        return CombinationSuggestion(muscles: pick.latest.pre.muscles, lastTrained: pick.latest.startedAt)
    }

    private static func identifiers(_ muscles: [Muscle]) -> [String] {
        muscles.map(\.rawValue).sorted()
    }

    func dailyActivity(days: Int, now: Date = Date(), calendar: Calendar = .current) -> [DayActivity] {
        guard days >= 1 else { return [] }
        let today = calendar.startOfDay(for: now)
        guard let first = calendar.date(byAdding: .day, value: 1 - days, to: today) else { return [] }
        return activity(from: calendar.startOfDay(for: first), count: days, calendar: calendar, workouts: state.sessions)
    }

    func weekActivity(now: Date = Date(), calendar: Calendar = .current) -> [DayActivity] {
        let today = calendar.startOfDay(for: now)
        let offset = (calendar.component(.weekday, from: today) - calendar.firstWeekday + 7) % 7
        guard let first = calendar.date(byAdding: .day, value: -offset, to: today) else { return [] }
        return activity(from: calendar.startOfDay(for: first), count: 7, calendar: calendar, workouts: state.sessions)
    }

    private func activity(from first: Date, count: Int, calendar: Calendar, workouts: [WorkoutSession]) -> [DayActivity] {
        var totals: [Date: (workouts: Int, sets: Int)] = [:]
        for session in workouts {
            let day = calendar.startOfDay(for: session.startedAt)
            let previous = totals[day] ?? (0, 0)
            totals[day] = (previous.workouts + 1, previous.sets + session.completedSets.count)
        }
        var result: [DayActivity] = []
        for index in 0..<count {
            guard let date = calendar.date(byAdding: .day, value: index, to: first) else { break }
            let day = calendar.startOfDay(for: date)
            let total = totals[day] ?? (0, 0)
            result.append(DayActivity(day: day, workouts: total.workouts, completedSets: total.sets))
        }
        return result
    }

    private func bestSet(_ sets: [WorkoutSet]) -> WorkoutSet? {
        heaviest(sets) ?? mostReps(sets)
    }

    private static func beats(_ set: WorkoutSet, _ previous: WorkoutSet) -> Bool {
        switch (set.weightKg, previous.weightKg) {
        case let (weight?, earlier?): return weight > earlier || (weight == earlier && set.reps > previous.reps)
        case let (weight?, nil): return weight >= 0
        case (nil, _?): return false
        case (nil, nil): return set.reps > previous.reps
        }
    }

    // Earlier means an earlier start, so importing an older workout later never reverses a comparison.
    func personalBests(in session: WorkoutSession) -> [PersonalBest] {
        let earlier = state.sessions.filter {
            $0.id != session.id && $0.endedAt != nil && $0.startedAt < session.startedAt
        }
        var seen: Set<String> = []
        var bests: [PersonalBest] = []
        for exercise in session.exercises {
            let id = exercise.exerciseID
            guard seen.insert(id).inserted else { continue }
            guard let current = bestSet(results(session, for: id).filter { !$0.isWarmup }),
                  let previous = bestSet(earlier.flatMap { results($0, for: id) }.filter { !$0.isWarmup }),
                  Self.beats(current, previous) else { continue }
            bests.append(PersonalBest(exerciseID: id, set: current, previous: previous))
        }
        return bests
    }

    func trend(exerciseID: String, days: Int, now: Date = Date(), calendar: Calendar = .current) -> [TrendPoint] {
        trend(exerciseID: exerciseID, in: sessions(inLast: days, ending: now, calendar: calendar))
    }

    func trend(exerciseID: String, in workouts: [WorkoutSession]) -> [TrendPoint] {
        let points: [TrendPoint] = workouts.compactMap { session in
            let sets = results(session, for: exerciseID).filter { !$0.isWarmup }
            // With unweighted bodyweight sets, retain the real highest-rep result.
            guard let set = heaviest(sets) ?? mostReps(sets) else { return nil }
            return TrendPoint(sessionID: session.id, date: set.completedAt ?? session.startedAt, set: set)
        }
        return points.sorted {
            if $0.date != $1.date { return $0.date < $1.date }
            return $0.sessionID.uuidString < $1.sessionID.uuidString
        }
    }
}
