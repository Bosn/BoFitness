import SwiftUI
import WidgetKit

struct WeeklyTrainingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WeeklyWidgetStorage.kind, provider: WeeklyTrainingProvider()) { entry in
            WeeklyTrainingWidgetView(entry: entry)
        }
        .configurationDisplayName("Weekly training")
        .description("See your workouts, total training time and new weight records for this week.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct WeeklyTrainingEntry: TimelineEntry {
    enum Content {
        case summary(WeeklyWidgetSummary)
        case missing
        case unavailable
    }

    let date: Date
    let timeZone: TimeZone
    let language: String
    let appearance: String
    let content: Content
    var unit: WeightUnit = .kg
}

struct WeeklyTrainingProvider: TimelineProvider {
    func placeholder(in context: Context) -> WeeklyTrainingEntry {
        Self.galleryEntry(at: .now, language: WeeklyWidgetStrings.resolvedLanguage("system"))
    }

    func getSnapshot(in context: Context, completion: @escaping (WeeklyTrainingEntry) -> Void) {
        let now = Date.now
        let source = WeeklyWidgetStorage.read()
        if context.isPreview {
            if case let .snapshot(snapshot) = source {
                completion(Self.galleryEntry(at: now, language: WeeklyWidgetStrings.resolvedLanguage(snapshot.language),
                                             appearance: snapshot.appearance, unit: snapshot.unit ?? .kg))
            } else {
                completion(Self.galleryEntry(at: now, language: WeeklyWidgetStrings.resolvedLanguage("system")))
            }
        } else {
            completion(entry(at: now, timeZone: .current, source: source))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WeeklyTrainingEntry>) -> Void) {
        let now = Date.now
        let zone = TimeZone.current
        let source = WeeklyWidgetStorage.read()
        let dates: [Date]
        if case let .snapshot(snapshot) = source {
            // WidgetKit can defer reloads. Publish all known transitions through the Monday boundary now.
            dates = snapshot.data.timelineDates(from: now, timeZone: zone)
        } else {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            let retry = now.addingTimeInterval(60 * 60)
            dates = [now, min(retry, calendar.dateInterval(of: .day, for: now)?.end ?? retry)]
        }
        let entries = dates.map { entry(at: $0, timeZone: zone, source: source) }
        completion(Timeline(entries: entries, policy: .after(dates[1])))
    }

    private func entry(at date: Date, timeZone: TimeZone, source: WeeklyWidgetReadResult) -> WeeklyTrainingEntry {
        switch source {
        case let .snapshot(snapshot):
            return WeeklyTrainingEntry(date: date, timeZone: timeZone,
                                       language: WeeklyWidgetStrings.resolvedLanguage(snapshot.language),
                                       appearance: snapshot.appearance,
                                       content: .summary(snapshot.data.summary(at: date, timeZone: timeZone)),
                                       unit: snapshot.unit ?? .kg)
        case .missing, .unavailable:
            let content: WeeklyTrainingEntry.Content
            if case .missing = source { content = .missing } else { content = .unavailable }
            return WeeklyTrainingEntry(date: date, timeZone: timeZone,
                                       language: WeeklyWidgetStrings.resolvedLanguage("system"),
                                       appearance: "system", content: content)
        }
    }

    // The gallery and WidgetKit placeholder use only this fictional week. Timelines always read the real snapshot.
    static func galleryEntry(at date: Date, language: String, appearance: String = "system",
                             unit: WeightUnit = .kg) -> WeeklyTrainingEntry {
        let zone = TimeZone.current
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let monday = WeeklyWidgetData.empty.summary(at: date, timeZone: zone).weekStart
        let dayOffset = calendar.dateComponents([.day], from: monday, to: calendar.startOfDay(for: date)).day ?? 0
        let trainingDays = [0, 2, 4].filter { $0 <= max(0, dayOffset) }
        let durations: [TimeInterval] = [42 * 60, 48 * 60, 40 * 60 + 30]
        let workouts = trainingDays.enumerated().map { index, days in
            let day = calendar.date(byAdding: .day, value: days, to: monday) ?? monday
            let start = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
            let end = start.addingTimeInterval(durations[index])
            return WeeklyWidgetWorkout(startedAt: start, endedAt: end, peaks: [
                WeeklyWidgetPeak(exerciseID: "bench", weightKg: index == trainingDays.count - 1 ? 62.5 : 55, achievedAt: end)
            ])
        }
        let sample = WeeklyWidgetData(workouts: workouts, earlierBestKg: ["bench": 55],
                                     exerciseNames: ["bench": ["en": "Bench press", "zh-Hans": "卧推",
                                                               "ja": "ベンチプレス", "ko": "벤치 프레스"]])
        let sampleDate = max(date, workouts.last?.endedAt ?? date)
        return WeeklyTrainingEntry(date: sampleDate, timeZone: zone, language: language, appearance: appearance,
                                   content: .summary(sample.summary(at: sampleDate, timeZone: zone)), unit: unit)
    }

}
