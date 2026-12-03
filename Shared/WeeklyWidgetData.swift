import Foundation

/// The highest actual numeric load reached for one exercise in a finished workout.
public struct WeeklyWidgetPeak: Codable, Equatable, Sendable {
    public let exerciseID: String
    public let weightKg: Double
    public let achievedAt: Date

    public init(exerciseID: String, weightKg: Double, achievedAt: Date) {
        self.exerciseID = exerciseID
        self.weightKg = weightKg
        self.achievedAt = achievedAt
    }
}

public struct WeeklyWidgetWorkout: Codable, Equatable, Sendable {
    public let startedAt: Date
    public let endedAt: Date
    public let peaks: [WeeklyWidgetPeak]

    public init(startedAt: Date, endedAt: Date, peaks: [WeeklyWidgetPeak]) {
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.peaks = peaks
    }
}

public struct WeeklyWidgetDay: Equatable, Sendable {
    public let date: Date
    public let trained: Bool
}

public struct WeeklyWidgetRecord: Equatable, Sendable {
    public let exerciseID: String
    public let weightKg: Double
    public let previousKg: Double
    public let achievedAt: Date
    private let names: [String: String]

    fileprivate init(peak: WeeklyWidgetPeak, previousKg: Double, names: [String: String]) {
        exerciseID = peak.exerciseID
        weightKg = peak.weightKg
        self.previousKg = previousKg
        achievedAt = peak.achievedAt
        self.names = names
    }

    public func name(language: String) -> String {
        let prefix = language.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first
        let code = prefix == "zh" ? "zh-Hans" : String(prefix ?? "zh")
        return names[code] ?? names["zh-Hans"] ?? names["en"] ?? exerciseID
    }

    /// A stable choice even when two imported sets have the same completion timestamp.
    fileprivate func isLater(than other: WeeklyWidgetRecord) -> Bool {
        if achievedAt != other.achievedAt { return achievedAt > other.achievedAt }
        if exerciseID != other.exerciseID { return exerciseID < other.exerciseID }
        if weightKg != other.weightKg { return weightKg > other.weightKg }
        return previousKg > other.previousKg
    }
}

public struct WeeklyWidgetSummary: Equatable, Sendable {
    public let weekStart: Date
    public let nextWeekStart: Date
    public let workoutCount: Int
    public let elapsedSeconds: TimeInterval
    public let days: [WeeklyWidgetDay]
    public let records: [WeeklyWidgetRecord]
    public var recordCount: Int { records.count }
    public var latestRecord: WeeklyWidgetRecord? { records.first }
}

/// Independent of the private workout library. Only recent/known future session
/// boundaries, exercise peaks, and the prior baselines needed for them travel to the widget.
public struct WeeklyWidgetData: Codable, Equatable, Sendable {
    public static let empty = WeeklyWidgetData(workouts: [], earlierBestKg: [:], exerciseNames: [:])
    public let schemaVersion: Int
    public let workouts: [WeeklyWidgetWorkout]
    public let earlierBestKg: [String: Double]
    public let exerciseNames: [String: [String: String]]

    public init(workouts: [WeeklyWidgetWorkout], earlierBestKg: [String: Double], exerciseNames: [String: [String: String]]) {
        schemaVersion = 1
        self.workouts = workouts
        self.earlierBestKg = earlierBestKg
        self.exerciseNames = exerciseNames
    }

    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try fields.decode(Int.self, forKey: .schemaVersion)
        guard schemaVersion == 1 else {
            throw DecodingError.dataCorruptedError(forKey: .schemaVersion, in: fields, debugDescription: "Unsupported weekly widget data version.")
        }
        workouts = try fields.decode([WeeklyWidgetWorkout].self, forKey: .workouts)
        earlierBestKg = try fields.decode([String: Double].self, forKey: .earlierBestKg)
        exerciseNames = try fields.decode([String: [String: String]].self, forKey: .exerciseNames)
        guard earlierBestKg.values.allSatisfy(\.isFinite),
              workouts.allSatisfy({ workout in
                  workout.startedAt <= workout.endedAt && workout.peaks.allSatisfy { peak in
                      peak.weightKg.isFinite && peak.achievedAt >= workout.startedAt && peak.achievedAt <= workout.endedAt
                  }
              }) else {
            throw DecodingError.dataCorruptedError(forKey: .workouts, in: fields, debugDescription: "Invalid weekly workout interval or load.")
        }
    }

    public static func week(containing now: Date, in zone: TimeZone) -> (calendar: Calendar, start: Date, end: Date) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        let today = calendar.startOfDay(for: now)
        let offset = (calendar.component(.weekday, from: today) + 5) % 7
        let monday = calendar.date(byAdding: .day, value: -offset, to: today) ?? today
        let start = calendar.startOfDay(for: monday)
        let following = calendar.date(byAdding: .weekOfYear, value: 1, to: start) ?? start.addingTimeInterval(7 * 86_400)
        return (calendar, start, calendar.startOfDay(for: following))
    }

    public func summary(at now: Date, timeZone: TimeZone = .current) -> WeeklyWidgetSummary {
        let week = Self.week(containing: now, in: timeZone)
        let eligible = workouts.filter { $0.endedAt <= now }
        let inWeek = eligible.filter { $0.startedAt >= week.start && $0.startedAt < week.end }
        let trainedDates = Set(inWeek.map { week.calendar.startOfDay(for: $0.startedAt) })
        let days = (0..<7).map { offset in
            let date = week.calendar.date(byAdding: .day, value: offset, to: week.start) ?? week.start
            let day = week.calendar.startOfDay(for: date)
            return WeeklyWidgetDay(date: day, trained: trainedDates.contains(day))
        }

        var best = earlierBestKg
        // Imported sessions with equal start times share their prior history.
        // Update the baseline only after comparing all sessions in each group.
        let byStart = Dictionary(grouping: eligible, by: \.startedAt)
        var latestByExercise: [String: WeeklyWidgetRecord] = [:]
        for start in byStart.keys.sorted() {
            let peaks = byStart[start, default: []].flatMap(\.peaks)
            if start >= week.start && start < week.end {
                for peak in peaks {
                    guard let earlier = best[peak.exerciseID], peak.weightKg > earlier else { continue }
                    let record = WeeklyWidgetRecord(peak: peak, previousKg: earlier, names: exerciseNames[peak.exerciseID] ?? [:])
                    if latestByExercise[peak.exerciseID].map({ record.isLater(than: $0) }) ?? true {
                        latestByExercise[peak.exerciseID] = record
                    }
                }
            }
            for peak in peaks {
                best[peak.exerciseID] = max(best[peak.exerciseID] ?? peak.weightKg, peak.weightKg)
            }
        }
        return WeeklyWidgetSummary(weekStart: week.start, nextWeekStart: week.end, workoutCount: inWeek.count,
                                   elapsedSeconds: inWeek.reduce(0) { $0 + $1.endedAt.timeIntervalSince($1.startedAt) },
                                   days: days, records: latestByExercise.values.sorted { $0.isLater(than: $1) })
    }

    /// Queue day highlights and Monday's reset even if WidgetKit postpones a reload.
    public func timelineDates(from date: Date, timeZone: TimeZone = .current) -> [Date] {
        let week = Self.week(containing: date, in: timeZone)
        var dates: Set<Date> = [date, week.end]
        var cursor = date
        while let tomorrow = week.calendar.dateInterval(of: .day, for: cursor)?.end,
              tomorrow > cursor, tomorrow < week.end {
            dates.insert(tomorrow)
            cursor = tomorrow
        }
        for workout in workouts where workout.endedAt > date && workout.endedAt <= week.end {
            dates.insert(workout.endedAt)
        }
        return dates.sorted()
    }
}
