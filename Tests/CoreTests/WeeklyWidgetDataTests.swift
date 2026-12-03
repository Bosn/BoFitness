import Combine
import Foundation
import XCTest
import BoFitWeeklyWidgetData
@testable import BoFitCore

final class WeeklyWidgetDataTests: XCTestCase {
    private var now = Date(timeIntervalSince1970: 1_750_000_000)
    private var directories: [URL] = []
    private let utc = TimeZone(secondsFromGMT: 0)!

    private func date(_ string: String) -> Date { ISO8601DateFormatter().date(from: string)! }
    private func advance(_ seconds: Double) { now.addTimeInterval(seconds) }

    private func store() -> WorkoutStore {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        directories.append(url)
        return WorkoutStore(directory: url, clock: { self.now }, chooseReference: { $0.first })
    }

    override func tearDownWithError() throws {
        for url in directories where FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
        directories = []
    }

    /// Each recorded exercise consumes ten seconds; a custom duration can leave the session idle afterward.
    @discardableResult
    private func record(_ store: WorkoutStore, at start: Date, sets: [(String, Double?, Int)], end: Date? = nil) -> UUID {
        now = start
        XCTAssertTrue(store.setPre(PreWorkout(muscles: [.chest], note: "Fictional private note")))
        XCTAssertTrue(store.startWorkout())
        for (exercise, load, reps) in sets {
            XCTAssertTrue(store.addExercise(id: exercise))
            advance(2)
            XCTAssertTrue(store.startSet())
            advance(3)
            XCTAssertTrue(store.completeSet())
            XCTAssertTrue(store.setWeight(load))
            XCTAssertTrue(store.setReps(reps))
            advance(5)
            XCTAssertTrue(store.finishExercise())
        }
        if let end { now = end }
        XCTAssertTrue(store.finishWorkout())
        let id = store.pendingReflectionID!
        XCTAssertTrue(store.dismissReflection())
        return id
    }

    func testLessAssistanceBeatsThePriorSignedLoad() throws {
        let local = store()
        record(local, at: date("2025-04-01T10:00:00Z"), sets: [("pull-up", nil, 8)])
        let firstAssisted = record(local, at: date("2025-05-01T10:00:00Z"), sets: [("pull-up", -47, 8)])
        let firstSession = try XCTUnwrap(local.sessions.first { $0.id == firstAssisted })
        XCTAssertTrue(local.personalBests(in: firstSession).isEmpty)
        let improved = record(local, at: date("2025-06-02T10:00:00Z"), sets: [("pull-up", -40, 8)])
        let improvedSession = try XCTUnwrap(local.sessions.first { $0.id == improved })
        XCTAssertEqual(local.personalBests(in: improvedSession).first?.previous.weightKg, -47)
        let payload = local.weeklyWidgetData(now: now)
        let decoded = try JSONDecoder().decode(WeeklyWidgetData.self, from: JSONEncoder().encode(payload))
        let summary = decoded.summary(at: now, timeZone: utc)
        XCTAssertEqual(summary.latestRecord?.previousKg, -47)
        XCTAssertEqual(summary.latestRecord?.weightKg, -40)
        XCTAssertEqual(summary.recordCount, 1)
    }

    func testLocalMondayWeekUsesStartsAndOnlyFinishedWorkouts() throws {
        let local = store()
        let shanghai = TimeZone(identifier: "Asia/Shanghai")!, losAngeles = TimeZone(identifier: "America/Los_Angeles")!
        let sunday = date("2025-06-01T15:59:55Z"), monday = date("2025-06-01T16:00:00Z")
        let cutoff = date("2025-06-01T18:00:00Z")
        record(local, at: sunday, sets: [("push-up", nil, 10)]) // finishes Monday in Shanghai
        record(local, at: monday, sets: [("push-up", nil, 12)])
        record(local, at: monday.addingTimeInterval(30), sets: [], end: monday.addingTimeInterval(45))
        XCTAssertTrue(local.setPre(PreWorkout(muscles: [.legs])))
        XCTAssertTrue(local.startWorkout())
        let data = local.weeklyWidgetData(now: cutoff)
        let east = data.summary(at: cutoff, timeZone: shanghai)
        XCTAssertEqual(east.weekStart, monday)
        XCTAssertEqual(east.nextWeekStart, date("2025-06-08T16:00:00Z"))
        XCTAssertEqual(east.workoutCount, 2)
        XCTAssertEqual(east.elapsedSeconds, 25)
        XCTAssertEqual(east.days.map(\.trained), [true, false, false, false, false, false, false])
        let west = data.summary(at: cutoff, timeZone: losAngeles)
        XCTAssertEqual(west.weekStart, date("2025-05-26T07:00:00Z"))
        XCTAssertEqual(west.workoutCount, 3)
        XCTAssertEqual(west.elapsedSeconds, 35)
        XCTAssertEqual(west.days.map(\.trained), [false, false, false, false, false, false, true])
        XCTAssertEqual(data.summary(at: east.nextWeekStart, timeZone: shanghai).workoutCount, 0)
        XCTAssertEqual(data.timelineDates(from: cutoff, timeZone: shanghai).last, east.nextWeekStart)
        let restored = try JSONDecoder().decode(WeeklyWidgetData.self, from: JSONEncoder().encode(data))
        XCTAssertEqual(restored.summary(at: cutoff, timeZone: losAngeles), west)
    }

    func testWeeksCrossDSTAndTheCalendarYear() {
        let zone = TimeZone(identifier: "America/New_York")!
        for (instant, monday, next, hours) in [
            ("2025-03-09T16:00:00Z", "2025-03-03T05:00:00Z", "2025-03-10T04:00:00Z", 167),
            ("2025-11-02T16:00:00Z", "2025-10-27T04:00:00Z", "2025-11-03T05:00:00Z", 169),
            ("2025-01-01T12:00:00Z", "2024-12-30T05:00:00Z", "2025-01-06T05:00:00Z", 168)
        ] {
            let summary = WeeklyWidgetData.empty.summary(at: date(instant), timeZone: zone)
            XCTAssertEqual(summary.weekStart, date(monday))
            XCTAssertEqual(summary.nextWeekStart, date(next))
            XCTAssertEqual(summary.nextWeekStart.timeIntervalSince(summary.weekStart), Double(hours * 3600))
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = zone
            XCTAssertEqual(summary.days.map { cal.component(.weekday, from: $0.date) }, [2, 3, 4, 5, 6, 7, 1])
            XCTAssertTrue(summary.days.allSatisfy { !$0.trained })
        }
    }

    func testTimelineQueuesLocalMidnightsKnownFinishesAndMondayReset() {
        let zone = TimeZone(identifier: "America/New_York")!
        let thursday = date("2025-03-06T14:00:00Z"), friday = date("2025-03-07T05:00:00Z")
        let fridayNoon = date("2025-03-07T17:00:00Z"), nextMonday = date("2025-03-10T04:00:00Z")
        let endpoints = [thursday, friday, fridayNoon, fridayNoon, nextMonday.addingTimeInterval(3600)]
        let workouts = endpoints.map { WeeklyWidgetWorkout(startedAt: $0.addingTimeInterval(-30), endedAt: $0, peaks: []) }
        let data = WeeklyWidgetData(workouts: workouts, earlierBestKg: [:], exerciseNames: [:])
        let dates = data.timelineDates(from: thursday, timeZone: zone)
        XCTAssertEqual(dates, [thursday, friday, fridayNoon, date("2025-03-08T05:00:00Z"),
                               date("2025-03-09T05:00:00Z"), nextMonday])
        XCTAssertEqual(dates.map { data.summary(at: $0, timeZone: zone).workoutCount }, [1, 2, 4, 4, 4, 0])
        // Spring-forward Sunday has 23 hours. A timeline starting at local
        // Sunday midnight still queues Monday midnight, using the new offset.
        XCTAssertEqual(WeeklyWidgetData.empty.timelineDates(from: date("2025-03-09T05:00:00Z"), timeZone: zone),
                       [date("2025-03-09T05:00:00Z"), nextMonday])
    }

    func testStrictWeightBestsIgnoreRepsAndFirstUseAndKeepTrueLatestIncrease() throws {
        let local = store(), bench = "barbell-bench-press"
        let old = date("2025-04-01T08:00:00Z"), monday = date("2025-06-02T08:00:00Z")
        record(local, at: old, sets: [(bench, 30, 8), ("push-up", 0, 10), ("dip", nil, 6), ("leg-press", 80, 8)])
        record(local, at: monday, sets: [(bench, 30, 14), ("dip", nil, 16), ("dumbbell-curl", 4, 8)])
        let tuesday = monday.addingTimeInterval(86_400)
        record(local, at: tuesday, sets: [(bench, 35, 8), (bench, 35, 12), ("dip", 1, 6)])
        let wednesday = tuesday.addingTimeInterval(86_400)
        record(local, at: wednesday, sets: [(bench, 37.5, 6), ("push-up", 2.5, 8), ("push-up", 2.5, 14)])
        let data = local.weeklyWidgetData(now: now)
        XCTAssertEqual(data.workouts.count, 3)
        XCTAssertEqual(data.earlierBestKg, [bench: 30, "push-up": 0])
        XCTAssertNil(data.exerciseNames["leg-press"])
        XCTAssertEqual(data.summary(at: monday.addingTimeInterval(50), timeZone: utc).recordCount, 0)
        let first = data.summary(at: tuesday.addingTimeInterval(80), timeZone: utc)
        XCTAssertEqual(first.recordCount, 1)
        XCTAssertEqual(first.latestRecord?.weightKg, 35)
        XCTAssertEqual(first.latestRecord?.previousKg, 30)
        XCTAssertEqual(first.latestRecord?.achievedAt, tuesday.addingTimeInterval(5))
        let latest = data.summary(at: now, timeZone: utc)
        XCTAssertEqual(latest.recordCount, 2)
        XCTAssertEqual(latest.latestRecord?.exerciseID, "push-up")
        XCTAssertEqual(latest.latestRecord?.previousKg, 0)
        XCTAssertEqual(latest.latestRecord?.weightKg, 2.5)
        XCTAssertEqual(latest.latestRecord?.achievedAt, wednesday.addingTimeInterval(15))
        XCTAssertEqual(latest.latestRecord?.name(language: "zh-CN"), "俯卧撑")
        XCTAssertEqual(latest.latestRecord?.name(language: "ko-KR"), "푸시업")
        let bytes = String(decoding: try JSONEncoder().encode(data), as: UTF8.self)
        XCTAssertFalse(bytes.contains("Fictional private note"))
        XCTAssertFalse(bytes.contains("difficulty"))
        XCTAssertFalse(bytes.contains("reps"))
        XCTAssertFalse(bytes.contains("leg-press"))

        let thursday = wednesday.addingTimeInterval(86_400)
        record(local, at: thursday, sets: [(bench, 40, 6)])
        let repeated = local.weeklyWidgetData(now: now).summary(at: now, timeZone: utc)
        XCTAssertEqual(repeated.recordCount, 2)
        XCTAssertEqual(repeated.latestRecord?.exerciseID, bench)
        XCTAssertEqual(repeated.latestRecord?.previousKg, 37.5)
        XCTAssertEqual(repeated.latestRecord?.weightKg, 40)
    }

    func testLatestRecordTiesAreDeterministicAndSameStartIsNotPrior() {
        let local = store()
        let prior = date("2025-06-01T08:00:00Z"), monday = date("2025-06-02T08:00:00Z")
        record(local, at: prior, sets: [("leg-press", 20, 8), ("barbell-squat", 20, 8)])
        record(local, at: monday, sets: [("leg-press", 25, 8), ("dumbbell-curl", 2, 8)])
        record(local, at: monday, sets: [("barbell-squat", 25, 8), ("dumbbell-curl", 4, 8)])
        let data = local.weeklyWidgetData(now: now)
        let summary = data.summary(at: now, timeZone: utc)
        XCTAssertEqual(summary.recordCount, 2)
        XCTAssertEqual(summary.latestRecord?.exerciseID, "barbell-squat")
        let reversed = WeeklyWidgetData(workouts: data.workouts.reversed(), earlierBestKg: data.earlierBestKg, exerciseNames: data.exerciseNames)
        XCTAssertEqual(reversed.summary(at: now, timeZone: utc), summary)
    }

    func testCompleteRecordListShowsLatestIncreasePerExerciseAndOrdersTiedTimes() {
        let local = store()
        let bench = "barbell-bench-press", leg = "leg-press", curl = "dumbbell-curl", lat = "lat-pulldown"
        let old = date("2025-05-01T08:00:00Z"), monday = date("2025-06-02T08:00:00Z"), tuesday = date("2025-06-03T08:00:00Z")
        record(local, at: old, sets: [(bench, 30, 8), (leg, 60, 8), (curl, 5, 8), (lat, 20, 8)])
        record(local, at: monday, sets: [(bench, 35, 8), (leg, 65, 8), (curl, 6, 8), (lat, 25, 8)])
        record(local, at: tuesday, sets: [(leg, 70, 8)])
        record(local, at: tuesday, sets: [(bench, 37.5, 6)])
        let report = local.weeklyWidgetData(now: now).summary(at: now, timeZone: utc)
        XCTAssertEqual(report.records.map(\.exerciseID), [bench, leg, lat, curl])
        XCTAssertEqual(report.records.map(\.weightKg), [37.5, 70, 25, 6])
        XCTAssertEqual(report.records.map(\.previousKg), [35, 65, 20, 5])
        XCTAssertEqual(report.records.map(\.achievedAt), [tuesday.addingTimeInterval(5), tuesday.addingTimeInterval(5),
                                                          monday.addingTimeInterval(35), monday.addingTimeInterval(25)])
        XCTAssertEqual(report.recordCount, 4)
        XCTAssertEqual(report.latestRecord, report.records.first)
    }

    func testImportedFutureFinishRolloverAndDeletionRecalculateEvidence() throws {
        let local = store(), remote = store(), exercise = "leg-press"
        let old = date("2025-05-01T08:00:00Z"), sunday = date("2025-06-01T18:00:00Z")
        let monday = date("2025-06-02T00:00:00Z"), start = monday.addingTimeInterval(3_600)
        let baseline = record(local, at: old, sets: [(exercise, 20, 10)])
        let imported = record(remote, at: start, sets: [(exercise, 25, 8)])
        let archive = try remote.prepareExport(.full)
        XCTAssertEqual(try local.importData(archive.data).inserted, 1)
        let data = local.weeklyWidgetData(now: sunday)
        XCTAssertEqual(data.summary(at: sunday, timeZone: utc).workoutCount, 0)
        XCTAssertEqual(data.timelineDates(from: sunday, timeZone: utc)[1], monday)
        XCTAssertEqual(data.summary(at: start.addingTimeInterval(9), timeZone: utc).workoutCount, 0)
        XCTAssertEqual(data.timelineDates(from: monday, timeZone: utc)[1], start.addingTimeInterval(10))
        let after = start.addingTimeInterval(10)
        XCTAssertEqual(data.summary(at: after, timeZone: utc).latestRecord?.previousKg, 20)
        XCTAssertTrue(local.deleteSession(id: baseline))
        XCTAssertEqual(local.weeklyWidgetData(now: after).summary(at: after, timeZone: utc).recordCount, 0)
        XCTAssertTrue(local.deleteSession(id: imported))
        let empty = local.weeklyWidgetData(now: after).summary(at: after, timeZone: utc)
        XCTAssertEqual(empty.workoutCount, 0)
        XCTAssertEqual(empty.elapsedSeconds, 0)
        XCTAssertTrue(empty.days.allSatisfy { !$0.trained })
        XCTAssertEqual(try local.importData(archive.data).inserted, 1)
        let recovered = local.weeklyWidgetData(now: after).summary(at: after, timeZone: utc)
        XCTAssertEqual(recovered.workoutCount, 1)
        XCTAssertEqual(recovered.recordCount, 0)
    }

    func testEarlierLongWorkoutBecomesHistoricalEvidenceOnlyAfterItsFinish() throws {
        let local = store(), remote = store(), bench = "barbell-bench-press"
        let first = date("2025-03-01T09:00:00Z"), oldStart = date("2025-04-01T09:00:00Z")
        let tuesday = date("2025-06-03T09:00:00Z"), wednesday = date("2025-06-04T09:00:00Z")
        record(local, at: first, sets: [(bench, 40, 8)])
        record(local, at: tuesday, sets: [(bench, 45, 8)])
        record(remote, at: oldStart, sets: [(bench, 50, 8)], end: wednesday)
        _ = try local.importData(remote.prepareExport(.full).data)
        let before = tuesday.addingTimeInterval(60)
        let data = local.weeklyWidgetData(now: before)
        let priorToFinish = data.summary(at: before, timeZone: utc)
        XCTAssertEqual(priorToFinish.workoutCount, 1)
        XCTAssertEqual(priorToFinish.latestRecord?.previousKg, 40)
        XCTAssertTrue(data.timelineDates(from: before, timeZone: utc).contains(wednesday))
        let after = data.summary(at: wednesday, timeZone: utc)
        XCTAssertEqual(after.workoutCount, 1)
        XCTAssertEqual(after.elapsedSeconds, 10)
        XCTAssertEqual(after.recordCount, 0)
    }

    func testWeeklyInsightsAndWidgetCountTheSameWorkoutsAndDays() {
        let local = store(), now = date("2025-03-09T16:00:00Z")
        record(local, at: date("2025-03-03T04:59:55Z"), sets: [("push-up", nil, 8)])
        record(local, at: date("2025-03-03T05:00:00Z"), sets: [("push-up", nil, 8)])
        record(local, at: date("2025-03-05T12:00:00Z"), sets: [], end: date("2025-03-05T12:03:00Z"))
        record(local, at: date("2025-03-05T13:00:00Z"), sets: [("barbell-squat", 30, 8)])
        record(local, at: date("2025-03-09T03:00:00Z"), sets: [("push-up", nil, 10)])
        record(local, at: date("2025-03-06T13:00:00Z"), sets: [("push-up", nil, 10)], end: date("2025-03-10T13:00:00Z"))
        let data = local.weeklyWidgetData(now: now)
        for (name, count, seconds) in [("America/New_York", 4, 210.0), ("America/Los_Angeles", 3, 200.0)] {
            let zone = TimeZone(identifier: name)!
            let app = local.weeklyInsights(now: now, timeZone: zone)
            let widget = data.summary(at: now, timeZone: zone)
            XCTAssertEqual(app.summary.sessions.count, count)
            XCTAssertEqual(app.summary.timing.elapsed, seconds)
            XCTAssertEqual(app.summary.sessions.count, widget.workoutCount)
            XCTAssertEqual(app.summary.timing.elapsed, widget.elapsedSeconds)
            XCTAssertEqual(app.activity.map(\.day), widget.days.map(\.date))
            XCTAssertEqual(app.activity.map { $0.workouts > 0 }, widget.days.map(\.trained))
            XCTAssertEqual(app.activity.map(\.completedSets).reduce(0, +), app.summary.completedSetCount)
        }
    }

    func testFinishedWorkoutNotificationsObserveOnlyCommittedChanges() throws {
        let local = store()
        var observed: [[UUID: Int]] = []
        let subscription = local.finishedWorkoutsDidChange.sink {
            observed.append(Dictionary(uniqueKeysWithValues: local.sessions.map { ($0.id, $0.revision) }))
        }
        defer { subscription.cancel() }
        XCTAssertFalse(local.finishWorkout())
        XCTAssertTrue(local.setPre(PreWorkout(muscles: [.legs], note: "Pre-workout draft")))
        XCTAssertTrue(local.startWorkout())
        XCTAssertTrue(local.addExercise(id: "leg-press"))
        XCTAssertTrue(local.startSet())
        XCTAssertTrue(local.completeSet())
        XCTAssertTrue(local.discardWorkout())
        XCTAssertTrue(observed.isEmpty)

        let id = record(local, at: date("2025-06-02T12:00:00Z"), sets: [("barbell-squat", 20, 8)])
        XCTAssertEqual(observed, [[id: 1]])
        XCTAssertTrue(local.setPost(sessionID: id, PostWorkout(note: "Only a reflection change")))
        let original = try local.prepareExport(.full)
        XCTAssertTrue(local.confirmExport(original))
        XCTAssertEqual(observed.count, 1)
        XCTAssertTrue(local.deleteSession(id: id))
        XCTAssertEqual(observed, [[id: 1], [:]])
        XCTAssertFalse(local.deleteSession(id: id))
        XCTAssertThrowsError(try local.importData(Data("broken".utf8)))
        XCTAssertEqual(observed.count, 2)
        XCTAssertEqual(try local.importData(original.data).inserted, 1)
        XCTAssertEqual(observed.last, [id: 2])
        let remote = store()
        _ = try remote.importData(original.data)
        XCTAssertTrue(remote.setPost(sessionID: id, PostWorkout(note: "Edited in imported revision")))
        let revised = try remote.prepareExport(.full)
        XCTAssertEqual(try local.importData(revised.data).updated, 1)
        XCTAssertEqual(observed.last, [id: 3])
        XCTAssertEqual(try local.importData(revised.data).skipped, 1)
        XCTAssertEqual(observed.count, 4)
    }
}
