import Combine
import BoFitWeeklyWidgetData
import Foundation
import XCTest
@testable import BoFitCore

private final class TestClock {
    var date = Date(timeIntervalSince1970: 1_750_000_000)
    func advance(_ seconds: TimeInterval) { date.addTimeInterval(seconds) }
}

final class WorkoutCoreTests: XCTestCase {
    private let clock = TestClock()
    private var folders: [URL] = []

    private func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("BoFitTests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        folders.append(folder)
        return folder
    }

    private func store(at url: URL) -> WorkoutStore {
        WorkoutStore(directory: url, clock: { self.clock.date }, chooseReference: { $0.first })
    }

    override func tearDownWithError() throws {
        for folder in folders { try FileManager.default.removeItem(at: folder) }
        folders.removeAll()
    }

    private func start(_ store: WorkoutStore, muscles: [Muscle] = [.chest, .triceps]) {
        XCTAssertTrue(store.setPre(PreWorkout(muscles: muscles)))
        XCTAssertTrue(store.startWorkout())
    }

    private func finish(_ store: WorkoutStore) -> UUID {
        XCTAssertTrue(store.finishWorkout())
        let id = store.pendingReflectionID!
        XCTAssertTrue(store.dismissReflection())
        return id
    }

    private func object(_ data: Data) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func replaceSession(_ data: Data, _ body: (inout [String: Any]) -> Void) throws -> Data {
        var root = try object(data)
        var sessions = try XCTUnwrap(root["sessions"] as? [[String: Any]])
        body(&sessions[0])
        root["sessions"] = sessions
        return try JSONSerialization.data(withJSONObject: root)
    }

    func testClipboardIncludesOneWorkoutWithCurrentNotesAndOrderedSetStates() throws {
        let workoutStore = store(at: try folder())
        start(workoutStore)
        let olderID = finish(workoutStore)
        clock.advance(60)
        start(workoutStore)
        let exercise = try XCTUnwrap(workoutStore.addCustomExercise(name: "示例卧推", primaryMuscle: .chest,
                                                                    convention: .includingBar))
        XCTAssertTrue(workoutStore.addExercise(id: exercise.id))
        XCTAssertTrue(workoutStore.setWeight(42.5))
        XCTAssertTrue(workoutStore.startSet())
        clock.advance(20)
        XCTAssertTrue(workoutStore.completeSet())
        clock.advance(30)
        XCTAssertTrue(workoutStore.startNextSet())
        clock.advance(5)
        let workoutID = finish(workoutStore)
        XCTAssertTrue(workoutStore.setPost(sessionID: workoutID, PostWorkout(feelings: [.feltStrong], note: "最新备注\nLine 2")))
        let expected = workoutStore.incrementalCount
        let text = try workoutStore.workoutClipboardText(sessionID: workoutID)
        let document = try object(Data(text.utf8))
        XCTAssertEqual(document["documentType"] as? String, "boFitWorkout")
        XCTAssertEqual(document["weightUnit"] as? String, "kg")
        XCTAssertEqual(document["status"] as? String, "completed")
        XCTAssertEqual(document["completedSetCount"] as? Int, 1)
        XCTAssertEqual(document["skippedSetCount"] as? Int, 3)
        XCTAssertFalse(text.contains(olderID.uuidString))
        let definitions = try XCTUnwrap(document["exerciseDefinitions"] as? [[String: Any]])
        XCTAssertEqual(definitions.count, 1)
        XCTAssertEqual(definitions[0]["weightConvention"] as? String, "includingBar")
        XCTAssertEqual((definitions[0]["names"] as? [String: String])?["zh-Hans"], "示例卧推")
        let workout = try XCTUnwrap(document["workout"] as? [String: Any])
        XCTAssertEqual(workout["id"] as? String, workoutID.uuidString)
        XCTAssertEqual((workout["post"] as? [String: Any])?["note"] as? String, "最新备注\nLine 2")
        XCTAssertEqual((workout["timingSeconds"] as? [String: Any])?["elapsed"] as? Int, 55)
        let entries = try XCTUnwrap(workout["exercises"] as? [[String: Any]])
        let sets = try XCTUnwrap(entries[0]["sets"] as? [[String: Any]])
        XCTAssertEqual(sets.compactMap { $0["status"] as? String }, ["completed", "skipped", "skipped", "skipped"])
        XCTAssertEqual(sets[0]["weightKg"] as? Double, 42.5)
        XCTAssertEqual(sets[0]["restSeconds"] as? Int, 30)
        XCTAssertEqual(sets[1]["exertionSeconds"] as? Int, 5)
        XCTAssertNil(sets[1]["weightKg"])
        XCTAssertNil(sets[2]["reps"])
        XCTAssertEqual(workoutStore.incrementalCount, expected)

        let archive = try object(workoutStore.prepareExport(.full).data)
        let exported = try XCTUnwrap(archive["sessions"] as? [[String: Any]])
        let exportedEntries = try XCTUnwrap(exported.first?["exercises"] as? [[String: Any]])
        XCTAssertEqual((exportedEntries.first?["sets"] as? [[String: Any]])?.count, 1)
        XCTAssertEqual((exportedEntries.first?["uncompletedIntervals"] as? [[String: Any]])?.count, 1)
    }

    func testSignedWeightsSurviveRelaunchAndBothTransferPaths() throws {
        let directory = try folder()
        let original = store(at: directory)
        start(original)
        XCTAssertTrue(original.addExercise(id: "pull-up"))
        XCTAssertTrue(original.startSet())
        clock.advance(10)
        XCTAssertTrue(original.completeSet())
        XCTAssertTrue(original.setWeight(-47))
        XCTAssertFalse(original.setWeight(.infinity))
        let id = finish(original)

        let reloaded = store(at: directory)
        XCTAssertEqual(reloaded.sessions.first?.completedSets.first?.weightKg, -47)
        let copied = try reloaded.workoutClipboardText(sessionID: id)
        XCTAssertTrue(copied.contains("\"weightKg\" : -47"))
        let archive = try reloaded.prepareExport(.full)
        let restored = store(at: try folder())
        XCTAssertEqual(try restored.importData(archive.data).inserted, 1)
        XCTAssertEqual(restored.sessions.first?.completedSets.first?.weightKg, -47)

        start(restored)
        XCTAssertTrue(restored.addExercise(id: "barbell-bench-press"))
        XCTAssertTrue(restored.startSet())
        XCTAssertTrue(restored.completeSet())
        XCTAssertTrue(restored.setWeight(-2.5))
        let otherID = finish(restored)
        XCTAssertEqual(restored.sessions.first(where: { $0.id == otherID })?.completedSets.first?.weightKg, -2.5)
    }

    func testFixedEZBarCurlsAreSeparateSearchableExercises() throws {
        let workoutStore = store(at: try folder())
        let wide = try XCTUnwrap(workoutStore.searchExercises("宽握杠铃二头弯举", muscles: [.biceps]).first)
        let close = try XCTUnwrap(workoutStore.searchExercises("narrow grip ez bar curl", muscles: [.biceps]).first)
        XCTAssertEqual(wide.id, "ez-bar-wide-grip-curl")
        XCTAssertEqual(close.id, "ez-bar-close-grip-curl")
        XCTAssertEqual(wide.convention, .includingBar)
        XCTAssertEqual(close.convention, .includingBar)
        XCTAssertEqual(Set(workoutStore.searchExercises("固定曲杆弯举", muscles: [.biceps]).map(\.id)), [wide.id, close.id])
    }

    func testTrendChangePreservesDecimalLoads() {
        func point(_ weight: Double?) -> TrendPoint {
            TrendPoint(sessionID: UUID(), date: clock.date, set: WorkoutSet(weightKg: weight))
        }
        XCTAssertEqual(point(49.125).weightChange(since: point(40)), 9.125)
        XCTAssertEqual(point(12.129).weightChange(since: point(12.125)), 0.004)
        XCTAssertEqual(point(43.6).weightChange(since: point(45.7)), -2.1)
        XCTAssertEqual(point(2.5).weightChange(since: point(nil)), 2.5)
        XCTAssertEqual(point(.greatestFiniteMagnitude).weightChange(since: point(0)), .greatestFiniteMagnitude)
    }

    func testCompleteSetStopsExertionAndRecordsTwoRealResultsOnly() throws {
        let location = try folder()
        var store = store(at: location)
        start(store)
        clock.advance(10)
        XCTAssertTrue(store.addExercise(id: "barbell-bench-press"))
        XCTAssertEqual(store.active?.currentExercise?.sets.count, 4)
        XCTAssertEqual(store.active?.currentExercise?.referenceWeight, 10)
        XCTAssertNil(store.exerciseHistory(id: "barbell-bench-press"))
        XCTAssertTrue(store.frequentWeights(id: "barbell-bench-press").isEmpty)
        clock.advance(20)
        XCTAssertTrue(store.startSet())
        let lifting = clock.date
        clock.advance(60)
        XCTAssertTrue(store.completeSet())
        let rest = clock.date
        clock.advance(60)
        XCTAssertTrue(store.setWeight(22.5))
        XCTAssertTrue(store.setReps(14))
        XCTAssertTrue(store.setDifficulty(.easy))
        XCTAssertFalse(store.completeSet())
        XCTAssertEqual(store.lastError, .invalidAction)
        store.clearError()
        store = self.store(at: location)
        XCTAssertEqual(store.active?.currentExercise?.currentSet?.startedAt, lifting)
        XCTAssertEqual(store.active?.currentExercise?.currentSet?.completedAt, rest)
        clock.advance(60)
        XCTAssertTrue(store.startNextSet())
        XCTAssertEqual(store.active?.currentExercise?.currentSet?.weightKg, 22.5)
        clock.advance(30)
        XCTAssertTrue(store.completeSet())
        XCTAssertTrue(store.setReps(6))
        XCTAssertTrue(store.setWeight(25))
        clock.advance(20)
        _ = finish(store)
        let session = try XCTUnwrap(store.sessions.first)
        XCTAssertEqual(session.completedSets.count, 2)
        XCTAssertEqual(session.timing(at: clock.date), WorkoutTiming(elapsed: 260, exertion: 90, rest: 140, preparation: 30))
        let previous = try XCTUnwrap(store.exerciseHistory(id: "barbell-bench-press")).previous
        XCTAssertEqual(previous.heaviest?.weightKg, 25)
        XCTAssertEqual(previous.heaviest?.reps, 6)
        XCTAssertEqual(previous.highestReps.weightKg, 22.5)
        XCTAssertEqual(previous.highestReps.completedAt, rest)

        let snapshot = try Data(contentsOf: location.appendingPathComponent("library.json"))
        let local = String(decoding: snapshot, as: UTF8.self)
        XCTAssertFalse(local.contains("\"timingSeconds\""))
        XCTAssertFalse(local.contains("\"exertionSeconds\""))
        XCTAssertFalse(local.contains("\"restSeconds\""))
        XCTAssertEqual(self.store(at: location).sessions[0].timing(at: clock.date), session.timing(at: clock.date))
        let root = try object(store.prepareExport(.full).data)
        let saved = try XCTUnwrap((root["sessions"] as? [[String: Any]])?.first)
        let exercise = try XCTUnwrap((saved["exercises"] as? [[String: Any]])?.first)
        XCTAssertEqual((saved["timingSeconds"] as? [String: Double])?["elapsed"], 260)
        XCTAssertEqual((exercise["timingSeconds"] as? [String: Double])?["rest"], 140)
        XCTAssertNil(exercise["referenceWeight"])
        XCTAssertNil(exercise["uncompletedIntervals"])
        let sets = try XCTUnwrap(exercise["sets"] as? [[String: Any]])
        XCTAssertEqual(sets.count, 2)
        XCTAssertEqual(sets[0]["exertionSeconds"] as? Double, 60)
        XCTAssertEqual(sets[0]["restSeconds"] as? Double, 120)
        start(store)
        XCTAssertTrue(store.addExercise(id: "barbell-bench-press"))
        XCTAssertNil(store.active?.currentExercise?.referenceWeight)
        XCTAssertEqual(store.active?.currentExercise?.currentSet?.weightKg, 22.5)
        XCTAssertEqual(store.active?.currentExercise?.currentSet?.reps, 14)
    }

    func testInterruptedSkippedAndPreparationOnlyExercisesRoundTrip() throws {
        let source = store(at: try folder())
        start(source)
        XCTAssertTrue(source.addExercise(id: "push-up"))
        XCTAssertTrue(source.startSet())
        clock.advance(35)
        XCTAssertTrue(source.finishExercise())
        clock.advance(10)
        XCTAssertTrue(source.addExercise(id: "push-up"))
        clock.advance(10)
        _ = finish(source)
        let archive = try source.prepareExport(.incremental)
        let root = try object(archive.data)
        let saved = try XCTUnwrap((root["sessions"] as? [[String: Any]])?.first)
        let exercises = try XCTUnwrap(saved["exercises"] as? [[String: Any]])
        XCTAssertEqual((exercises[0]["sets"] as? [Any])?.count, 0)
        XCTAssertEqual((exercises[1]["sets"] as? [Any])?.count, 0)
        let interval = try XCTUnwrap((exercises[0]["uncompletedIntervals"] as? [[String: Any]])?.first)
        XCTAssertEqual(interval["exertionSeconds"] as? Double, 35)
        XCTAssertNil(interval["weightKg"])
        XCTAssertNil(interval["reps"])
        XCTAssertNil(interval["difficulty"])
        let target = store(at: try folder())
        _ = try target.importData(archive.data)
        XCTAssertEqual(target.sessions[0].timing(at: clock.date), source.sessions[0].timing(at: clock.date))
        XCTAssertEqual(target.sessions[0].completedSets.count, 0)
    }

    func testReflectionsPersistThroughRelaunchAndDoNotAffectDuration() throws {
        let url = try folder()
        var store = store(at: url)
        let before = PreWorkout(muscles: [.back], feeling: .littleTired, note: "First line\nSecond line")
        XCTAssertTrue(store.setPre(before))
        clock.advance(100)
        store = self.store(at: url)
        XCTAssertEqual(store.pre, before)
        XCTAssertTrue(store.startWorkout())
        clock.advance(45)
        XCTAssertTrue(store.finishWorkout())
        let id = try XCTUnwrap(store.pendingReflectionID)
        let post = PostWorkout(feelings: [.steady, .tooEasy], recovery: true, note: "A\nB")
        clock.advance(60)
        XCTAssertTrue(store.setPost(sessionID: id, post))
        store = self.store(at: url)
        XCTAssertEqual(store.pendingReflectionID, id)
        XCTAssertEqual(store.sessions[0].pre, before)
        XCTAssertEqual(store.sessions[0].post, post)
        XCTAssertEqual(store.sessions[0].timing(at: clock.date).elapsed, 45)
        XCTAssertTrue(store.dismissReflection())
        XCTAssertTrue(store.updateReflections(sessionID: id, pre: PreWorkout(muscles: [.back], note: "Text only"),
                                              post: PostWorkout(note: "Only text")))
        XCTAssertEqual(store.sessions[0].revision, 3)
        let copy = self.store(at: try folder())
        _ = try copy.importData(store.prepareExport(.full).data)
        XCTAssertEqual(store.sessions[0], copy.sessions[0])
    }

    func testStableNamesCustomLoadValidationAndBodyweight() throws {
        let store = store(at: try folder())
        XCTAssertEqual(store.searchExercises("LAT PULL DOWN", muscles: [.back]).first?.id, "lat-pulldown")
        let def = try XCTUnwrap(store.searchExercises("高位", muscles: [.back]).first)
        XCTAssertEqual(def.id, "lat-pulldown")
        XCTAssertEqual(def.name(language: "zh-CN"), "高位下拉")
        XCTAssertEqual(def.name(language: "ko-KR"), "랫 풀다운")
        let custom = try XCTUnwrap(store.addCustomExercise(name: "Custom press", primaryMuscle: .chest,
                                                           convention: .machineDisplay))
        start(store)
        XCTAssertTrue(store.addExercise(id: custom.id))
        XCTAssertNil(store.active?.currentExercise?.currentSet?.weightKg)
        XCTAssertTrue(store.startSet())
        XCTAssertTrue(store.completeSet())
        XCTAssertFalse(store.finishWorkout())
        XCTAssertEqual(store.lastError, .invalidSet)
        XCTAssertNotNil(store.active)
        XCTAssertFalse(store.startNextSet())
        XCTAssertFalse(store.setReps(0))
        XCTAssertFalse(store.setWeight(.infinity))
        XCTAssertTrue(store.setReps(19))
        XCTAssertTrue(store.setWeight(3.25))
        XCTAssertTrue(store.addExercise(id: custom.id))
        XCTAssertEqual(store.active?.currentExercise?.currentSet?.weightKg, 3.25)
        XCTAssertTrue(store.addSet())
        XCTAssertEqual(store.active?.currentExercise?.sets.count, 5)
        XCTAssertTrue(store.skipSet())
        XCTAssertTrue(store.finishExercise())
        XCTAssertTrue(store.addExercise(id: "push-up"))
        XCTAssertTrue(store.startSet())
        XCTAssertTrue(store.completeSet())
        _ = finish(store)
        let summary = store.summary(days: 7, now: clock.date)
        XCTAssertEqual(summary.completedSetCount, 2)
        XCTAssertEqual(summary.setsByMuscle, [.chest: 2])
        XCTAssertNil(store.exerciseHistory(id: "push-up")?.previous.heaviest)
        XCTAssertEqual(store.trend(exerciseID: "push-up", days: 7, now: clock.date).count, 1)
        let target = self.store(at: try folder())
        _ = try target.importData(store.prepareExport(.full).data)
        XCTAssertEqual(target.definition(id: custom.id), custom)
        XCTAssertEqual(target.frequentWeights(id: custom.id), [3.25])
        XCTAssertEqual(target.exerciseHistory(id: custom.id)?.previous.highestReps.reps, 19)
    }

    func testNextSetStartsFromThePreviousResultAndThePlanFollowsTheWorkingSet() throws {
        let store = store(at: try folder())
        start(store)
        XCTAssertTrue(store.addExercise(id: "barbell-bench-press"))
        XCTAssertTrue(store.setWeight(45))
        XCTAssertTrue(store.setReps(12))
        var sets = try XCTUnwrap(store.active?.currentExercise?.sets)
        XCTAssertEqual(sets.map(\.reps), [12, 12, 12, 12])
        XCTAssertEqual(sets.map(\.weightKg), [45, 45, 45, 45])
        XCTAssertTrue(store.startSet())
        clock.advance(30)
        XCTAssertTrue(store.completeSet())
        clock.advance(60)
        XCTAssertTrue(store.startNextSet())
        var current = try XCTUnwrap(store.active?.currentExercise?.currentSet)
        XCTAssertEqual(current.weightKg, 45)
        XCTAssertEqual(current.reps, 12)

        // A change to the working set reaches only the planned sets after it, never a recorded set.
        XCTAssertTrue(store.setReps(8))
        XCTAssertTrue(store.setWeight(47.5))
        sets = try XCTUnwrap(store.active?.currentExercise?.sets)
        XCTAssertEqual(sets.map(\.reps), [12, 8, 8, 8])
        XCTAssertEqual(sets.map(\.weightKg), [45, 47.5, 47.5, 47.5])
        clock.advance(30)
        XCTAssertTrue(store.completeSet())
        clock.advance(60)
        XCTAssertTrue(store.startNextSet())
        XCTAssertTrue(store.skipSet())
        current = try XCTUnwrap(store.active?.currentExercise?.currentSet)
        XCTAssertEqual(current.status, .planned)
        XCTAssertEqual(current.reps, 8)
        XCTAssertEqual(current.weightKg, 47.5)
        XCTAssertTrue(store.addSet())
        XCTAssertEqual(store.active?.currentExercise?.sets.last?.reps, 8)
        XCTAssertEqual(store.active?.currentExercise?.sets.last?.weightKg, 47.5)
        _ = finish(store)

        // The next workout starts the exercise from the previous workout’s first recorded set.
        clock.advance(3_600)
        start(store)
        XCTAssertTrue(store.addExercise(id: "barbell-bench-press"))
        sets = try XCTUnwrap(store.active?.currentExercise?.sets)
        XCTAssertEqual(sets.map(\.reps), [12, 12, 12, 12])
        XCTAssertEqual(sets.map(\.weightKg), [45, 45, 45, 45])
        XCTAssertTrue(store.addExercise(id: "push-up"))
        XCTAssertEqual(store.active?.currentExercise?.currentSet?.reps, WorkoutSet.defaultReps)
    }

    func testEditingTheWorkingSetNeverChangesItsPhase() throws {
        let store = store(at: try folder())
        start(store)
        XCTAssertTrue(store.addExercise(id: "barbell-bench-press"))
        XCTAssertFalse(store.completeSet())
        XCTAssertEqual(store.lastError, .invalidAction)
        store.clearError()
        XCTAssertTrue(store.setWeight(40))
        XCTAssertEqual(store.active?.currentExercise?.currentSet?.status, .planned)
        XCTAssertTrue(store.startSet())
        let started = clock.date
        clock.advance(25)
        XCTAssertTrue(store.setWeight(42.5))
        XCTAssertTrue(store.setReps(11))
        XCTAssertTrue(store.setDifficulty(.veryHard))
        var set = try XCTUnwrap(store.active?.currentExercise?.currentSet)
        XCTAssertEqual(set.status, .lifting)
        XCTAssertEqual(set.startedAt, started)
        XCTAssertNil(set.completedAt)
        clock.advance(5)
        XCTAssertTrue(store.completeSet())
        let completed = clock.date
        clock.advance(40)
        XCTAssertTrue(store.setReps(10))
        set = try XCTUnwrap(store.active?.currentExercise?.currentSet)
        XCTAssertEqual(set.status, .resting)
        XCTAssertEqual(set.completedAt, completed)
        XCTAssertNil(set.restEndedAt)
        XCTAssertEqual(set.exertion(at: clock.date), 30)
        XCTAssertFalse(store.completeSet())
    }

    func testCorrectionsChangeOnlyTheResultOfACompletedSet() throws {
        let location = try folder()
        var store = store(at: location)
        start(store)
        XCTAssertTrue(store.addExercise(id: "barbell-bench-press"))
        XCTAssertTrue(store.setWeight(45))
        XCTAssertTrue(store.setReps(12))
        XCTAssertTrue(store.startSet())
        clock.advance(30)
        XCTAssertTrue(store.completeSet())
        clock.advance(60)
        XCTAssertTrue(store.startNextSet())
        let session = try XCTUnwrap(store.active)
        let bench = try XCTUnwrap(session.currentExercise)
        let first = SetReference(sessionID: session.id, exerciseID: bench.id, setID: bench.sets[0].id)
        let lifting = SetReference(sessionID: session.id, exerciseID: bench.id, setID: bench.sets[1].id)
        let planned = SetReference(sessionID: session.id, exerciseID: bench.id, setID: bench.sets[2].id)
        let before = try XCTUnwrap(store.recordedSet(first))

        // Corrections inside the workout in progress: the working set keeps its phase.
        XCTAssertTrue(store.correctReps(10, of: first))
        XCTAssertTrue(store.correctWeight(-2.5, of: first))
        var after = try XCTUnwrap(store.recordedSet(first))
        XCTAssertEqual(after.reps, 10)
        XCTAssertEqual(after.weightKg, -2.5)
        XCTAssertEqual(after.status, .completed)
        XCTAssertEqual(after.startedAt, before.startedAt)
        XCTAssertEqual(after.completedAt, before.completedAt)
        XCTAssertEqual(after.restEndedAt, before.restEndedAt)
        XCTAssertEqual(store.active?.currentExercise?.currentSet?.status, .lifting)
        XCTAssertEqual(store.active?.currentExercise?.sets[2].reps, 12)
        XCTAssertFalse(store.correctReps(9, of: lifting))
        XCTAssertEqual(store.lastError, .invalidAction)
        XCTAssertFalse(store.correctReps(9, of: planned))
        XCTAssertFalse(store.correctReps(0, of: first))
        XCTAssertEqual(store.lastError, .invalidSet)
        XCTAssertFalse(store.correctWeight(nil, of: first))
        XCTAssertEqual(store.lastError, .invalidSet)
        XCTAssertFalse(store.correctWeight(.nan, of: first))
        store.clearError()

        // A finished exercise of the workout in progress.
        clock.advance(30)
        XCTAssertTrue(store.completeSet())
        XCTAssertTrue(store.addExercise(id: "push-up"))
        XCTAssertTrue(store.startSet())
        clock.advance(20)
        XCTAssertTrue(store.completeSet())
        let pushUps = try XCTUnwrap(store.active?.currentExercise)
        let pushUp = SetReference(sessionID: session.id, exerciseID: pushUps.id, setID: pushUps.sets[0].id)
        XCTAssertTrue(store.correctReps(11, of: SetReference(sessionID: session.id, exerciseID: bench.id,
                                                              setID: bench.sets[1].id)))
        XCTAssertEqual(store.active?.exercises[0].sets[1].reps, 11)
        clock.advance(60)
        let id = finish(store)
        let timing = try XCTUnwrap(store.sessions.first).timing(at: clock.date)

        // A finished workout: a new revision, one change notice per real change, the timing untouched.
        var notices = 0
        let subscription = store.finishedWorkoutsDidChange.sink { notices += 1 }
        defer { subscription.cancel() }
        XCTAssertEqual(store.sessions.first?.revision, 1)
        XCTAssertTrue(store.correctWeight(50, of: first))
        XCTAssertTrue(store.correctWeight(50, of: first))
        XCTAssertTrue(store.correctWeight(nil, of: pushUp))
        XCTAssertEqual(store.sessions.first?.revision, 2)
        XCTAssertEqual(notices, 1)
        XCTAssertEqual(store.exerciseHistory(id: "barbell-bench-press")?.previous.heaviest?.weightKg, 50)
        XCTAssertEqual(try XCTUnwrap(store.sessions.first).timing(at: clock.date), timing)
        XCTAssertFalse(store.correctReps(5, of: SetReference(sessionID: UUID(), exerciseID: bench.id, setID: first.setID)))
        XCTAssertEqual(store.lastError, .invalidAction)

        store = self.store(at: location)
        after = try XCTUnwrap(store.recordedSet(first))
        XCTAssertEqual(after.weightKg, 50)
        XCTAssertEqual(after.reps, 10)
        XCTAssertEqual(store.sessions.first?.id, id)
        XCTAssertEqual(store.sessions.first?.revision, 2)
    }

    func testChineseTextSurvivesAllExportModesAndLaterRevision() throws {
        let sourceURL = try folder()
        var source = store(at: sourceURL)
        let name = "高位绳索夹胸（Cable A2）"
        let before = "今天练胸，状态不错！\n器械 A2，先试 7.5 kg。"
        let after = "练完了：最后 2 次很难。\n下次再试 Café / Cafe\u{301}。"
        let updatedBefore = before + "\n补记：左侧也完成了。"
        let updatedAfter = after + "\n补记：第 4 组换了握把。"
        let custom = try XCTUnwrap(source.addCustomExercise(name: name, primaryMuscle: .chest, convention: .machineDisplay))
        XCTAssertTrue(source.searchExercises("绳索夹", muscles: [.chest]).contains { $0.id == custom.id })
        XCTAssertTrue(source.setPre(PreWorkout(muscles: [.chest], note: before)))
        XCTAssertTrue(source.startWorkout())
        XCTAssertTrue(source.addExercise(id: custom.id))
        XCTAssertTrue(source.startSet())
        clock.advance(15)
        XCTAssertTrue(source.completeSet())
        XCTAssertTrue(source.setWeight(7.5))
        let sessionID = finish(source)
        XCTAssertTrue(source.setPost(sessionID: sessionID, PostWorkout(note: after)))
        let prior = try source.prepareExport(.full)
        XCTAssertTrue(source.updateReflections(sessionID: sessionID, pre: PreWorkout(muscles: [.chest], note: updatedBefore),
                                               post: PostWorkout(note: updatedAfter)))
        source = self.store(at: sourceURL)
        let latestRevision = source.sessions[0].revision
        let range = ExportDateRange(start: clock.date, end: clock.date)

        // Compare UTF-8 code units, including line breaks and two forms of accented Latin.
        func verify(_ data: Data, pre: String, post: String) throws {
            let root = try object(data)
            let row = try XCTUnwrap((root["sessions"] as? [[String: Any]])?.first)
            let preText = try XCTUnwrap((row["pre"] as? [String: Any])?["note"] as? String)
            let postText = try XCTUnwrap((row["post"] as? [String: Any])?["note"] as? String)
            XCTAssertEqual(Data(preText.utf8), Data(pre.utf8))
            XCTAssertEqual(Data(postText.utf8), Data(post.utf8))
            let def = try XCTUnwrap((root["exercises"] as? [[String: Any]])?.first { $0["id"] as? String == custom.id })
            let chinese = try XCTUnwrap((def["names"] as? [String: String])?["zh-Hans"])
            XCTAssertEqual(Data(chinese.utf8), Data(name.utf8))
        }
        try verify(prior.data, pre: before, post: after)
        for mode in ExportMode.allCases {
            let exported = try source.prepareExport(mode, range: mode == .dateRange ? range : nil)
            XCTAssertEqual(exported.sessionIDs, [sessionID])
            try verify(exported.data, pre: updatedBefore, post: updatedAfter)
            let destination = self.store(at: try folder())
            _ = try destination.importData(prior.data)
            XCTAssertEqual(try destination.importData(exported.data), ImportSummary(updated: 1))
            XCTAssertEqual(destination.sessions.first?.revision, latestRevision)
            XCTAssertTrue(destination.searchExercises("高位绳索", muscles: [.chest]).contains { $0.id == custom.id })
            XCTAssertEqual(destination.incrementalCount, 0)
            try verify(destination.prepareExport(.full).data, pre: updatedBefore, post: updatedAfter)
            try verify(destination.prepareExport(.dateRange, range: range).data, pre: updatedBefore, post: updatedAfter)
        }
    }

    func testExportReceiptRevisionsAndAtomicImport() throws {
        let source = store(at: try folder()), target = store(at: try folder())
        start(source)
        let a = finish(source)
        let first = try source.prepareExport(.incremental)
        XCTAssertEqual(first.sessionIDs, [a])
        XCTAssertEqual(source.incrementalCount, 1)
        XCTAssertTrue(source.confirmExport(first))
        XCTAssertTrue(source.setPost(sessionID: a, PostWorkout(note: "Updated after export")))
        clock.advance(10)
        start(source)
        let b = finish(source)
        XCTAssertEqual(try source.prepareExport(.incremental).sessionIDs, [b])
        let full = try source.prepareExport(.full)
        XCTAssertEqual(full.sessionIDs, [a, b])
        XCTAssertEqual(try target.importData(first.data), ImportSummary(inserted: 1))
        XCTAssertEqual(target.incrementalCount, 0)
        XCTAssertEqual(try target.importData(full.data), ImportSummary(inserted: 1, updated: 1))
        XCTAssertEqual(try target.importData(full.data), ImportSummary(skipped: 2))
        XCTAssertEqual(target.sessions.first(where: { $0.id == a })?.post.note, "Updated after export")
        var root = try object(full.data)
        var rows = try XCTUnwrap(root["sessions"] as? [[String: Any]])
        rows[0]["id"] = UUID().uuidString
        rows[1]["revision"] = -1
        root["sessions"] = rows
        let invalid = try JSONSerialization.data(withJSONObject: root)
        XCTAssertThrowsError(try target.importData(invalid))
        XCTAssertEqual(target.sessions.count, 2)
    }

    func testHistoryUsesLastWorkoutRealPairsAndBreaksTiesByRecency() throws {
        let source = store(at: try folder())
        func recordSet(load: Double, reps: Int) {
            clock.advance(15)
            XCTAssertTrue(source.completeSet())
            XCTAssertTrue(source.setWeight(load))
            XCTAssertTrue(source.setReps(reps))
            clock.advance(10)
        }
        start(source)
        XCTAssertTrue(source.addExercise(id: "machine-chest-press"))
        XCTAssertTrue(source.startSet())
        recordSet(load: 50, reps: 18)
        _ = finish(source)
        start(source)
        XCTAssertTrue(source.addExercise(id: "machine-chest-press"))
        XCTAssertTrue(source.startSet())
        recordSet(load: 30, reps: 6)
        XCTAssertTrue(source.startNextSet())
        recordSet(load: 30, reps: 8)
        XCTAssertTrue(source.addExercise(id: "machine-chest-press"))
        XCTAssertTrue(source.startSet())
        recordSet(load: 30, reps: 8)
        let heavyTime = source.active?.currentExercise?.currentSet?.completedAt
        XCTAssertTrue(source.startNextSet())
        recordSet(load: 15, reps: 14)
        XCTAssertTrue(source.startNextSet())
        recordSet(load: 20, reps: 14)
        _ = finish(source)
        let history = try XCTUnwrap(source.exerciseHistory(id: "machine-chest-press"))
        let previous = history.previous
        XCTAssertEqual(previous.heaviest?.completedAt, heavyTime)
        XCTAssertEqual(previous.highestReps.weightKg, 20)
        XCTAssertEqual(previous.highestReps.reps, 14)
        XCTAssertEqual(history.allTime.heaviest?.weightKg, 50)
        XCTAssertEqual(history.allTime.highestReps.reps, 18)
        XCTAssertEqual(source.trend(exerciseID: "machine-chest-press", days: 30, now: clock.date).map { $0.set.weightKg }, [50, 30])
        XCTAssertEqual(source.searchExercises("", muscles: [.chest]).first?.id, "machine-chest-press")
        let target = self.store(at: try folder())
        let data = try source.prepareExport(.full).data
        _ = try target.importData(data)
        let collision = try replaceSession(data) { $0["id"] = UUID().uuidString }
        XCTAssertThrowsError(try target.importData(collision)) { XCTAssertEqual($0 as? WorkoutError, .invalidImport) }
        XCTAssertEqual(target.sessions.count, 2)
    }

    func testPoundsRemainKilogramsInTheLibraryClipboardAndArchive() throws {
        let kg = WeightUnit.lb.kilograms(100)
        XCTAssertEqual(kg, 45.359237, accuracy: 1e-12)
        XCTAssertEqual(WeightUnit.kg.kilograms(kg), kg)
        XCTAssertEqual(WeightUnit.lb.value(forKg: kg), 100, accuracy: 1e-12)
        XCTAssertEqual(WeightUnit.lb.kilograms(-47), -21.31884139, accuracy: 1e-12)
        for language in ["en", "zh-Hans", "ja", "ko"] {
            let locale = Locale(identifier: language)
            XCTAssertEqual(WeightUnit.lb.number(kg, locale: locale), "100")
            XCTAssertEqual(WeightUnit.kg.number(kg, locale: locale), "45.36")
            XCTAssertEqual(WeightUnit.lb.number(55, locale: locale), "121.25")
        }
        let location = try folder()
        let source = store(at: location)
        start(source)
        XCTAssertTrue(source.addExercise(id: "barbell-bench-press"))
        XCTAssertTrue(source.startSet())
        XCTAssertTrue(source.setWeight(kg))
        clock.advance(10)
        XCTAssertTrue(source.completeSet())
        let id = finish(source)
        XCTAssertEqual(store(at: location).sessions.first?.completedSets.first?.weightKg, kg)
        let clipboard = try object(Data(source.workoutClipboardText(sessionID: id).utf8))
        XCTAssertEqual(clipboard["weightUnit"] as? String, "kg")
        let archive = try source.prepareExport(.full).data
        XCTAssertEqual(try object(archive)["weightUnit"] as? String, "kg")
        let copy = store(at: try folder())
        XCTAssertEqual(try copy.importData(archive).inserted, 1)
        XCTAssertEqual(copy.sessions.first?.completedSets.first?.weightKg, kg)
    }

    func testConsecutiveWorkingRecordsEachFireOnceAcrossUnitsAndRepeatedExercises() throws {
        let source = store(at: try folder())
        let exercise = "barbell-bench-press"
        var records: [WorkoutSet] = []
        func complete(_ kg: Double) {
            XCTAssertTrue(source.setWeight(kg))
            clock.advance(5)
            XCTAssertTrue(source.completeSet { records.append($0) })
        }
        start(source)
        XCTAssertTrue(source.addExercise(id: exercise))
        XCTAssertTrue(source.startSet())
        complete(40)
        XCTAssertTrue(records.isEmpty)
        XCTAssertTrue(source.startNextSet())
        complete(42)
        XCTAssertEqual(records.map(\.weightKg), [42])
        _ = finish(source)

        clock.advance(60)
        start(source)
        XCTAssertTrue(source.addExercise(id: exercise))
        XCTAssertTrue(source.startSet())
        complete(45)
        XCTAssertTrue(source.startNextSet())
        let pounds = WeightUnit.lb.kilograms(100)
        complete(pounds)
        XCTAssertTrue(source.startNextSet())
        complete(50)
        XCTAssertFalse(source.completeSet { records.append($0) })
        source.clearError()
        XCTAssertTrue(source.startNextSet())
        XCTAssertTrue(source.setReps(20))
        complete(50)
        XCTAssertTrue(source.finishExercise())
        XCTAssertTrue(source.addExercise(id: exercise))
        XCTAssertTrue(source.startSet())
        complete(49)
        XCTAssertEqual(records.map(\.weightKg), [42, 45, pounds, 50])
        XCTAssertEqual(Set(records.map(\.id)).count, 4)
    }

    func testWarmupsStayInTheLogAndOnlyWorkingWeightBreakthroughsCelebrateOnCompletion() throws {
        let location = try folder()
        let source = store(at: location)
        let exercise = "barbell-bench-press"
        var records: [Double] = []
        func complete() {
            clock.advance(10)
            XCTAssertTrue(source.completeSet { if let kg = $0.weightKg { records.append(kg) } })
        }

        start(source)
        XCTAssertTrue(source.addExercise(id: exercise))
        XCTAssertEqual(source.active?.currentExercise?.currentSet?.reps, 12)
        XCTAssertTrue(source.setWarmup(true))
        XCTAssertTrue(source.setWeight(70))
        XCTAssertTrue(source.setReps(15))
        XCTAssertTrue(source.startSet())
        complete()
        XCTAssertFalse(source.setWarmup(false))
        source.clearError()
        XCTAssertTrue(source.startNextSet())
        XCTAssertFalse(try XCTUnwrap(source.active?.currentExercise?.currentSet).isWarmup)
        XCTAssertTrue(source.setWarmup(true))
        XCTAssertTrue(source.setWarmup(false))
        XCTAssertTrue(source.setWeight(45))
        XCTAssertTrue(source.setReps(9))
        XCTAssertTrue(source.setDifficulty(.hard))
        complete()
        _ = finish(source)
        XCTAssertTrue(records.isEmpty)

        clock.advance(60)
        start(source)
        XCTAssertTrue(source.addExercise(id: exercise))
        XCTAssertEqual(source.active?.currentExercise?.currentSet?.weightKg, 70)
        XCTAssertEqual(source.active?.currentExercise?.currentSet?.reps, 15)
        XCTAssertEqual(source.exerciseHistory(id: exercise)?.previous.heaviest?.weightKg, 45)
        XCTAssertEqual(source.exerciseHistory(id: exercise)?.allTime.highestReps.reps, 9)
        XCTAssertTrue(source.setWarmup(true))
        XCTAssertTrue(source.setDifficulty(.veryEasy))
        XCTAssertTrue(source.startSet())
        complete()
        XCTAssertTrue(records.isEmpty)
        XCTAssertTrue(source.startNextSet())
        XCTAssertTrue(source.setWeight(48))
        XCTAssertEqual(records, [])
        complete()
        XCTAssertEqual(records, [48])
        XCTAssertTrue(source.startNextSet())
        XCTAssertFalse(source.setWarmup(true))
        source.clearError()
        XCTAssertTrue(source.setReps(16))
        complete()
        XCTAssertEqual(records, [48])
        let latestID = finish(source)
        let latest = try XCTUnwrap(source.sessions.first)
        XCTAssertEqual(source.personalBests(in: latest).map { $0.set.weightKg }, [48])
        XCTAssertEqual(source.trend(exerciseID: exercise, in: source.sessions).map { $0.set.weightKg }, [45, 48])
        XCTAssertEqual(source.weeklyWidgetData(now: clock.date).workouts.flatMap(\.peaks).map(\.weightKg).sorted(), [45, 48])

        let restored = store(at: location)
        XCTAssertEqual(restored.sessions.first?.completedSets.map(\.isWarmup), [true, false, false])
        XCTAssertEqual(restored.sessions.first?.completedSets.first?.difficulty, .veryEasy)
        let imported = store(at: try folder())
        XCTAssertEqual(try imported.importData(source.prepareExport(.full).data).inserted, 2)
        XCTAssertEqual(imported.sessions.first?.completedSets.map(\.isWarmup), [true, false, false])
        XCTAssertTrue(try source.workoutClipboardText(sessionID: latestID).contains("\"isWarmup\" : true"))
    }

    func testInclusiveDateRangeAcrossDSTAndReceipt() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let iso = ISO8601DateFormatter()
        func date(_ raw: String) -> Date { iso.date(from: raw)! }
        let day = date("2025-03-09T18:00:00Z") // Spring forward, a 23-hour local day.
        let range = ExportDateRange(start: day, end: day, timeZone: zone)
        let startOfDay = date("2025-03-09T05:00:00Z"), nextDay = date("2025-03-10T04:00:00Z")
        XCTAssertEqual(try range.interval(), startOfDay..<nextDay)
        XCTAssertFalse(range.contains(startOfDay.addingTimeInterval(-1)))
        XCTAssertTrue(range.contains(nextDay.addingTimeInterval(-1)))
        XCTAssertFalse(range.contains(nextDay))
        let fall = date("2025-11-02T18:00:00Z")
        let fallDay = try ExportDateRange(start: fall, end: fall, timeZone: zone).interval()
        XCTAssertEqual(fallDay.upperBound.timeIntervalSince(fallDay.lowerBound), 25 * 3600)
        let source = store(at: try folder())
        clock.date = startOfDay.addingTimeInterval(-10); start(source)
        clock.advance(20) // A straddling session is outside because it started on the prior day.
        let excluded = finish(source)
        clock.date = nextDay.addingTimeInterval(-0.0001); start(source)
        let included = finish(source)
        clock.date = nextDay; start(source)
        let tomorrow = finish(source)
        let selected = try source.prepareExport(.dateRange, range: range)
        XCTAssertEqual(selected.sessionIDs, [included])
        XCTAssertEqual(source.incrementalCount, 3)
        XCTAssertTrue(source.confirmExport(selected))
        XCTAssertEqual(try source.prepareExport(.incremental).sessionIDs, [excluded, tomorrow])
        XCTAssertEqual(try source.prepareExport(.dateRange, range: range).sessionIDs, [included])
        let multi = ExportDateRange(start: day, end: nextDay, timeZone: zone)
        XCTAssertEqual(try source.prepareExport(.dateRange, range: multi).sessionIDs, [included, tomorrow])
        let header = try object(selected.data)
        let metadata = try XCTUnwrap(header["dateRange"] as? [String: String])
        XCTAssertEqual(metadata, ["startDate": "2025-03-09", "endDate": "2025-03-09", "timeZoneID": zone.identifier])
        let target = store(at: try folder())
        XCTAssertEqual(try target.importData(selected.data), ImportSummary(inserted: 1))
        XCTAssertThrowsError(try source.prepareExport(.dateRange)) { XCTAssertEqual($0 as? WorkoutError, .invalidDateRange) }
        XCTAssertThrowsError(try source.prepareExport(.dateRange, range: ExportDateRange(start: nextDay, end: day, timeZone: zone)))
    }

    func testMigratesOldStoreAfterValidationAndImportsLegacyRecords() throws {
        let url = try folder(), source = store(at: url)
        start(source)
        XCTAssertTrue(source.addExercise(id: "barbell-bench-press"))
        XCTAssertTrue(source.setDifficulty(.veryHard))
        XCTAssertTrue(source.startSet())
        XCTAssertTrue(source.completeSet())
        _ = finish(source)
        let file = url.appendingPathComponent("library.json")
        var legacy = try object(Data(contentsOf: file))
        legacy["schemaVersion"] = 2
        let v2 = try JSONSerialization.data(withJSONObject: legacy)
        try v2.write(to: file)
        let upgraded = store(at: url)
        XCTAssertEqual(upgraded.sessions.first?.completedSets.first?.isWarmup, false)
        XCTAssertEqual(upgraded.sessions.first?.completedSets.first?.difficulty, .veryHard)
        XCTAssertEqual(try Data(contentsOf: url.appendingPathComponent("library.v2.backup.json")), v2)
        legacy["schemaVersion"] = 1
        legacy.removeValue(forKey: "documentType")
        let original = try JSONSerialization.data(withJSONObject: legacy)
        try original.write(to: file)
        let restored = store(at: url)
        XCTAssertNil(restored.lastError)
        XCTAssertEqual(restored.sessions.count, 1)
        XCTAssertEqual(try Data(contentsOf: url.appendingPathComponent("library.v1.backup.json")), original)
        XCTAssertEqual(try object(Data(contentsOf: file))["schemaVersion"] as? Int, WorkoutFormat.storeVersion)
        let export = try source.prepareExport(.full)
        var oldArchive = try object(replaceSession(export.data) {
            $0.removeValue(forKey: "pre")
            $0.removeValue(forKey: "post")
            $0["futureOptionalField"] = "ignore me"
        })
        oldArchive["schemaVersion"] = 1
        oldArchive.removeValue(forKey: "documentType")
        let target = store(at: try folder())
        _ = try target.importData(JSONSerialization.data(withJSONObject: oldArchive))
        XCTAssertEqual(target.sessions[0].pre.feeling, nil)
        XCTAssertEqual(target.sessions[0].pre.muscles, [.chest, .triceps])
        XCTAssertEqual(target.sessions[0].post, PostWorkout())
        oldArchive["schemaVersion"] = 999
        XCTAssertThrowsError(try target.importData(JSONSerialization.data(withJSONObject: oldArchive))) {
            XCTAssertEqual($0 as? WorkoutError, .unsupportedVersion)
        }
        XCTAssertEqual(target.sessions.count, 1)
        legacy["schemaVersion"] = 999
        let future = try JSONSerialization.data(withJSONObject: legacy)
        try future.write(to: file)
        let locked = store(at: url)
        XCTAssertEqual(locked.lastError, .unsupportedVersion)
        XCTAssertFalse(locked.setPre(PreWorkout(muscles: [.legs])))
        XCTAssertEqual(try Data(contentsOf: file), future)
        let damaged = Data("damaged".utf8)
        try damaged.write(to: file)
        let broken = store(at: url)
        XCTAssertEqual(broken.lastError, .storage)
        XCTAssertFalse(broken.setPre(PreWorkout(muscles: [.legs])))
        XCTAssertEqual(try Data(contentsOf: file), damaged)
    }

    // MARK: 0.2.0 rules

    private func utc(_ raw: String) -> Date {
        ISO8601DateFormatter().date(from: raw)!
    }

    private func calendar(_ zone: String = "UTC", firstWeekday: Int = 2) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    private func session(_ store: WorkoutStore, _ id: UUID) throws -> WorkoutSession {
        try XCTUnwrap(store.sessions.first { $0.id == id })
    }

    @discardableResult
    private func record(_ store: WorkoutStore, _ muscles: [Muscle], at date: Date,
                        _ body: (WorkoutStore) -> Void = { _ in }) -> UUID {
        clock.date = date
        start(store, muscles: muscles)
        body(store)
        clock.advance(30)
        return finish(store)
    }

    private func perform(_ store: WorkoutStore, _ exerciseID: String, weights: [Double?], reps: [Int]) {
        XCTAssertLessThanOrEqual(reps.count, 4)
        clock.advance(30)
        XCTAssertTrue(store.addExercise(id: exerciseID))
        for index in reps.indices {
            XCTAssertTrue(index == 0 ? store.startSet() : store.startNextSet())
            clock.advance(40)
            XCTAssertTrue(store.completeSet())
            XCTAssertTrue(store.setWeight(weights[index]))
            XCTAssertTrue(store.setReps(reps[index]))
            clock.advance(60)
        }
    }

    private func lift(_ store: WorkoutStore, _ exerciseID: String, _ sets: [(Double, Int)]) {
        perform(store, exerciseID, weights: sets.map { Optional($0.0) }, reps: sets.map { $0.1 })
    }

    private func bodyweight(_ store: WorkoutStore, _ exerciseID: String, reps: [Int]) {
        perform(store, exerciseID, weights: [Double?](repeating: nil, count: reps.count), reps: reps)
    }

    func testSuggestionPrefersTheLongestRestedRepeatedCombination() throws {
        let cal = calendar()
        let now = utc("2025-06-20T12:00:00Z")
        func daysAgo(_ days: Int, hour: Int = 9) -> Date {
            now.addingTimeInterval(Double(-days * 86_400 + (hour - 12) * 3_600))
        }
        let store = store(at: try folder())
        XCTAssertNil(store.suggestedCombination(now: now, calendar: cal))
        XCTAssertNil(store.lastTrained([.chest, .triceps]))
        record(store, [.chest, .triceps], at: daysAgo(10))
        record(store, [.back, .biceps], at: daysAgo(8))
        let chest = daysAgo(6)
        record(store, [.triceps, .chest], at: chest)
        let back = daysAgo(3)
        record(store, [.back, .biceps], at: back)
        XCTAssertEqual(store.suggestedCombination(now: now, calendar: cal),
                       CombinationSuggestion(muscles: [.triceps, .chest], lastTrained: chest))
        XCTAssertEqual(store.lastTrained([.chest, .triceps]), chest)
        XCTAssertEqual(store.lastTrained([.biceps, .back]), back)
        XCTAssertNil(store.lastTrained([.legs]))
        XCTAssertNil(store.lastTrained([]))

        // A single, older leg workout is not a candidate while repeated combinations exist.
        record(store, [.legs], at: daysAgo(20))
        let suggestion = try XCTUnwrap(store.suggestedCombination(now: now, calendar: cal))
        XCTAssertEqual(suggestion.muscles, [.triceps, .chest])
        clock.date = now
        XCTAssertTrue(store.setPre(PreWorkout(muscles: suggestion.muscles)))
        XCTAssertTrue(store.startWorkout())
        XCTAssertEqual(store.active?.pre.muscles, [.triceps, .chest])

        // Workouts before the 42-day window do not count; the window's first day does.
        let single = self.store(at: try folder())
        record(single, [.back, .biceps], at: daysAgo(50))
        let outside = daysAgo(42, hour: 23)
        record(single, [.back, .biceps], at: outside)
        let legs = daysAgo(5)
        record(single, [.legs], at: legs)
        XCTAssertEqual(single.suggestedCombination(now: now, calendar: cal),
                       CombinationSuggestion(muscles: [.legs], lastTrained: legs))
        XCTAssertEqual(single.lastTrained([.back, .biceps]), outside)
        let edge = self.store(at: try folder())
        record(edge, [.back, .biceps], at: outside)
        XCTAssertNil(edge.suggestedCombination(now: now, calendar: cal))
        let firstDay = daysAgo(41, hour: 0)
        XCTAssertEqual(firstDay, cal.date(byAdding: .day, value: -41, to: cal.startOfDay(for: now)))
        record(edge, [.shoulders], at: firstDay)
        XCTAssertEqual(edge.suggestedCombination(now: now, calendar: cal)?.muscles, [.shoulders])

        // Equal most recent starts fall back to the sorted muscle identifiers.
        let tie = self.store(at: try folder())
        record(tie, [.chest, .triceps], at: daysAgo(4))
        record(tie, [.biceps, .back], at: daysAgo(4))
        XCTAssertEqual(tie.suggestedCombination(now: now, calendar: cal),
                       CombinationSuggestion(muscles: [.biceps, .back], lastTrained: daysAgo(4)))
    }

    func testWeekAndDailyActivityFollowTheCalendarAcrossAMonthBoundary() throws {
        let shanghai = calendar("Asia/Shanghai", firstWeekday: 2)
        let now = utc("2025-07-02T02:00:00Z") // Wednesday 2 July, 10:00 in Shanghai.
        let store = store(at: try folder())
        record(store, [.legs], at: utc("2025-06-29T10:00:00Z")) // Sunday 29 June, local.
        record(store, [.chest], at: utc("2025-06-29T23:30:00Z")) { bodyweight($0, "push-up", reps: [12, 10]) }
        record(store, [.back], at: utc("2025-06-30T10:00:00Z"))
        record(store, [.shoulders], at: utc("2025-07-01T11:00:00Z"))
        record(store, [.legs], at: utc("2025-07-02T01:00:00Z"))

        let week = store.weekActivity(now: now, calendar: shanghai)
        XCTAssertEqual(week.count, 7)
        XCTAssertEqual(week.first?.day, utc("2025-06-29T16:00:00Z")) // Monday 30 June, local midnight.
        XCTAssertEqual(week.first?.id, week.first?.day)
        XCTAssertEqual(week.map(\.workouts), [2, 1, 1, 0, 0, 0, 0])
        XCTAssertEqual(week.map(\.completedSets), [2, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(week.last?.day, utc("2025-07-05T16:00:00Z"))
        let sundayFirst = store.weekActivity(now: now, calendar: calendar("Asia/Shanghai", firstWeekday: 1))
        XCTAssertEqual(sundayFirst.first?.day, utc("2025-06-28T16:00:00Z"))
        XCTAssertEqual(sundayFirst.map(\.workouts), [1, 2, 1, 1, 0, 0, 0])

        let days = store.dailyActivity(days: 5, now: now, calendar: shanghai)
        XCTAssertEqual(days.map(\.day), [utc("2025-06-27T16:00:00Z"), utc("2025-06-28T16:00:00Z"),
                                         utc("2025-06-29T16:00:00Z"), utc("2025-06-30T16:00:00Z"),
                                         utc("2025-07-01T16:00:00Z")])
        XCTAssertEqual(days.map(\.workouts), [0, 1, 2, 1, 1])
        XCTAssertEqual(days.map(\.completedSets), [0, 0, 2, 0, 0])
        XCTAssertEqual(store.dailyActivity(days: 30, now: now, calendar: shanghai).count, 30)
        XCTAssertEqual(store.dailyActivity(days: 30, now: now, calendar: shanghai).map(\.workouts).reduce(0, +), 5)
        XCTAssertTrue(store.dailyActivity(days: 0, now: now, calendar: shanghai).isEmpty)
        // In UTC both 29 June sessions share one day.
        XCTAssertEqual(store.dailyActivity(days: 4, now: now, calendar: calendar()).map(\.workouts), [2, 1, 1, 1])
        XCTAssertEqual(store.dailyActivity(days: 4, now: now, calendar: shanghai).map(\.workouts), [1, 2, 1, 1])
    }

    func testReportsIncludeTheWholeFirstDayWhenTodaySkippedMidnight() throws {
        // On 9 March, Havana's clock jumped directly from 23:59:59 to 01:00.
        let havana = calendar("America/Havana")
        let now = utc("2025-03-09T16:00:00Z")
        let store = store(at: try folder())
        let sessionID = record(store, [.chest], at: utc("2025-03-03T05:30:00Z")) { bodyweight($0, "push-up", reps: [12]) }
        let bars = store.dailyActivity(days: 7, now: now, calendar: havana)
        XCTAssertEqual(bars.first?.completedSets, 1)
        XCTAssertEqual(store.summary(days: 7, now: now, calendar: havana).sessions.map(\.id), [sessionID])
        XCTAssertEqual(store.trend(exerciseID: "push-up", days: 7, now: now, calendar: havana).map(\.id), [sessionID])

        let range = ExportDateRange(start: now, end: now, timeZone: havana.timeZone)
        XCTAssertEqual(try range.interval(), utc("2025-03-09T05:00:00Z")..<utc("2025-03-10T04:00:00Z"))
        let included = record(store, [.legs], at: utc("2025-03-10T03:30:00Z"))
        let nextDay = record(store, [.back], at: utc("2025-03-10T04:00:00Z"))
        let selected = try store.prepareExport(.dateRange, range: range)
        XCTAssertEqual(selected.sessionIDs, [included])
        let copy = self.store(at: try folder())
        XCTAssertEqual(try copy.importData(selected.data), ImportSummary(inserted: 1))

        // 0.1 selected both of these records on that date. Restore its original
        // file in full, while new exports continue to use the corrected range.
        var archived = try object(selected.data)
        let full = try object(store.prepareExport(.full).data)
        let rows = try XCTUnwrap(full["sessions"] as? [[String: Any]])
        archived["sessions"] = rows.filter { ($0["id"] as? String) == nextDay.uuidString || ($0["id"] as? String) == included.uuidString }
        let legacyCopy = self.store(at: try folder())
        XCTAssertEqual(try legacyCopy.importData(JSONSerialization.data(withJSONObject: archived)), ImportSummary(inserted: 2))
        XCTAssertEqual(try legacyCopy.prepareExport(.dateRange, range: range).sessionIDs, [included])
    }

    func testTrendUsesSetDatesWhenImportedWorkoutsOverlap() throws {
        let local = store(at: try folder()), other = store(at: try folder())
        clock.date = utc("2025-06-01T08:00:00Z")
        start(local)
        lift(local, "barbell-bench-press", [(30, 8)])
        // The lifter left the first session open beyond the end of a separately imported session.
        clock.date = utc("2025-06-01T15:00:00Z")
        let first = finish(local)
        let second = record(other, [.chest], at: utc("2025-06-01T12:00:00Z")) {
            lift($0, "barbell-bench-press", [(35, 8)])
        }
        _ = try local.importData(other.prepareExport(.full).data)
        let points = local.trend(exerciseID: "barbell-bench-press", days: 7, now: utc("2025-06-02T12:00:00Z"))
        XCTAssertEqual(points.map(\.sessionID), [first, second])
        XCTAssertEqual(points.map(\.date), points.map(\.date).sorted())
        XCTAssertEqual(points.map { $0.set.weightKg }, [30, 35])
        start(local)
        XCTAssertTrue(local.addExercise(id: "barbell-bench-press"))
        XCTAssertEqual(local.active?.currentExercise?.currentSet?.weightKg, 35)
    }

    func testExportReceiptAfterDeletionMarksOnlySurvivingSnapshotIDs() throws {
        let url = try folder()
        var source = store(at: url)
        let deleted = record(source, [.back], at: utc("2025-06-01T09:00:00Z"))
        let retained = record(source, [.legs], at: utc("2025-06-02T09:00:00Z"))
        let pending = try source.prepareExport(.incremental)
        XCTAssertTrue(source.deleteSession(id: deleted))
        let later = record(source, [.shoulders], at: utc("2025-06-03T09:00:00Z"))
        XCTAssertTrue(source.confirmExport(pending))
        source = self.store(at: url)
        XCTAssertNil(source.lastError)
        XCTAssertFalse(source.isExported(sessionID: deleted))
        XCTAssertTrue(source.isExported(sessionID: retained))
        XCTAssertEqual(try source.prepareExport(.incremental).sessionIDs, [later])
    }

    func testPersonalBestsCompareTheBestSetWithEarlierWorkouts() throws {
        let store = store(at: try folder())
        let first = record(store, [.chest, .biceps], at: utc("2025-06-01T09:00:00Z")) { s in
            lift(s, "barbell-bench-press", [(50, 8), (50, 6)])
            bodyweight(s, "push-up", reps: [15])
            lift(s, "dumbbell-curl", [(12, 10)])
        }
        let second = record(store, [.chest, .biceps], at: utc("2025-06-03T09:00:00Z")) { s in
            lift(s, "dumbbell-curl", [(12, 12), (12, 8)])
            lift(s, "barbell-bench-press", [(52.5, 5)])
            lift(s, "lateral-raise", [(6, 12)])
            bodyweight(s, "push-up", reps: [18])
        }
        let third = record(store, [.chest, .biceps], at: utc("2025-06-05T09:00:00Z")) { s in
            lift(s, "barbell-bench-press", [(52.5, 5)])
            lift(s, "dumbbell-curl", [(10, 15)])
            lift(s, "push-up", [(10, 5)])
        }
        let fourth = record(store, [.chest], at: utc("2025-06-07T09:00:00Z")) { s in
            bodyweight(s, "push-up", reps: [30])
        }

        XCTAssertTrue(store.personalBests(in: try session(store, first)).isEmpty)
        let earlierBench = try XCTUnwrap(try session(store, first).completedSets.first)
        let bests = store.personalBests(in: try session(store, second))
        XCTAssertEqual(bests.map(\.exerciseID), ["dumbbell-curl", "barbell-bench-press", "push-up"])
        guard bests.count == 3 else { return }
        XCTAssertEqual(bests[0].set.reps, 12)
        XCTAssertEqual(bests[0].previous.reps, 10)
        XCTAssertEqual(bests[1].set.weightKg, 52.5)
        XCTAssertEqual(bests[1].previous, earlierBench)
        XCTAssertEqual(bests[1].previous.weightKg, 50)
        XCTAssertEqual(bests[1].previous.reps, 8)
        XCTAssertNotNil(bests[1].previous.completedAt)
        XCTAssertEqual(bests[1].id, bests[1].set.id)
        XCTAssertNil(bests[2].set.weightKg)
        XCTAssertEqual(bests[2].set.reps, 18)
        XCTAssertEqual(bests[2].previous.reps, 15)

        // Equal weight and reps, or a lighter set with more reps, is no new best; a first weighted set is.
        let weighted = store.personalBests(in: try session(store, third))
        XCTAssertEqual(weighted.map(\.exerciseID), ["push-up"])
        XCTAssertEqual(weighted.first?.set.weightKg, 10)
        XCTAssertEqual(weighted.first?.previous.reps, 18)
        XCTAssertTrue(store.personalBests(in: try session(store, fourth)).isEmpty)
    }

    func testImportingAnOlderWorkoutKeepsTheComparisonDirection() throws {
        let local = store(at: try folder()), other = store(at: try folder())
        let recent = record(local, [.chest], at: utc("2025-06-10T09:00:00Z")) { lift($0, "barbell-bench-press", [(60, 5)]) }
        XCTAssertTrue(local.personalBests(in: try session(local, recent)).isEmpty)
        let older = record(other, [.chest], at: utc("2025-06-03T09:00:00Z")) { lift($0, "barbell-bench-press", [(55, 6)]) }
        _ = try local.importData(other.prepareExport(.full).data)
        let bests = local.personalBests(in: try session(local, recent))
        XCTAssertEqual(bests.map(\.exerciseID), ["barbell-bench-press"])
        XCTAssertEqual(bests.first?.previous.weightKg, 55)
        XCTAssertTrue(local.personalBests(in: try session(local, older)).isEmpty)
        record(other, [.chest], at: utc("2025-06-05T09:00:00Z")) { lift($0, "barbell-bench-press", [(62.5, 3)]) }
        _ = try local.importData(other.prepareExport(.full).data)
        XCTAssertTrue(local.personalBests(in: try session(local, recent)).isEmpty)
    }

    func testDeletingAWorkoutClearsItsLedgerEntryAndKeepsTheLibraryLoadable() throws {
        let url = try folder()
        var store = store(at: url)
        let exported = record(store, [.legs], at: utc("2025-06-01T09:00:00Z")) { lift($0, "barbell-squat", [(80, 5)]) }
        let archive = try store.prepareExport(.full)
        XCTAssertTrue(store.confirmExport(archive))
        let kept = record(store, [.back, .biceps], at: utc("2025-06-02T09:00:00Z"))
        XCTAssertTrue(store.isExported(sessionID: exported))
        XCTAssertFalse(store.isExported(sessionID: kept))
        XCTAssertEqual(store.incrementalCount, 1)

        XCTAssertTrue(store.deleteSession(id: exported))
        XCTAssertEqual(store.sessions.map(\.id), [kept])
        XCTAssertFalse(store.isExported(sessionID: exported))
        XCTAssertTrue(store.state.exportedSessionIDs.isEmpty)
        XCTAssertEqual(store.incrementalCount, 1)
        XCTAssertFalse(store.recentCombinations.contains { Set($0) == [.legs] })
        XCTAssertEqual(try store.prepareExport(.full).sessionIDs, [kept])
        XCTAssertNotNil(store.definition(id: "barbell-squat"))
        XCTAssertNil(store.lastTrained([.legs]))

        store = self.store(at: url)
        XCTAssertNil(store.lastError)
        XCTAssertFalse(store.unreadable)
        XCTAssertEqual(store.sessions.map(\.id), [kept])
        XCTAssertEqual(try store.importData(archive.data), ImportSummary(inserted: 1))
        XCTAssertTrue(store.isExported(sessionID: exported))
        XCTAssertEqual(store.incrementalCount, 1)
        XCTAssertTrue(store.deleteSession(id: kept))
        XCTAssertEqual(store.incrementalCount, 0)

        // Deleting the workout that awaits its reflection returns Train to the ready state.
        clock.date = utc("2025-06-03T09:00:00Z")
        start(store, muscles: [.shoulders])
        XCTAssertTrue(store.finishWorkout())
        let pending = try XCTUnwrap(store.pendingReflectionID)
        XCTAssertTrue(store.deleteSession(id: pending))
        XCTAssertNil(store.pendingReflectionID)
        start(store, muscles: [.shoulders])
        let activeID = try XCTUnwrap(store.active?.id)
        XCTAssertFalse(store.deleteSession(id: activeID))
        XCTAssertEqual(store.lastError, .invalidAction)
        XCTAssertNotNil(store.active)
        store.clearError()
        XCTAssertFalse(store.deleteSession(id: UUID()))
        XCTAssertEqual(store.lastError, .invalidAction)

        store = self.store(at: url)
        XCTAssertNil(store.lastError)
        XCTAssertEqual(store.sessions.map(\.id), [exported])
        XCTAssertEqual(store.active?.id, activeID)
        XCTAssertNil(store.pendingReflectionID)
    }

    func testDiscardingAWorkoutLeavesHistoryAndTheLedgerUnchanged() throws {
        let url = try folder()
        var store = store(at: url)
        XCTAssertFalse(store.discardWorkout())
        XCTAssertEqual(store.lastError, .invalidAction)
        let kept = record(store, [.chest], at: utc("2025-06-01T09:00:00Z"))
        let ledger = store.state.exportedSessionIDs
        XCTAssertTrue(store.setPre(PreWorkout(muscles: [.legs], feeling: .great, note: "Started by mistake")))
        XCTAssertTrue(store.startWorkout())
        XCTAssertTrue(store.addExercise(id: "leg-press"))
        XCTAssertTrue(store.startSet())
        XCTAssertTrue(store.discardWorkout())
        XCTAssertNil(store.active)
        XCTAssertNil(store.pendingReflectionID)
        XCTAssertEqual(store.pre, PreWorkout())
        XCTAssertEqual(store.sessions.map(\.id), [kept])
        XCTAssertEqual(store.incrementalCount, 1)
        XCTAssertEqual(store.state.exportedSessionIDs, ledger)
        store = self.store(at: url)
        XCTAssertNil(store.lastError)
        XCTAssertNil(store.active)
        XCTAssertEqual(store.sessions.map(\.id), [kept])
        start(store, muscles: [.legs])
    }

    func testCustomExerciseCanBeDeletedOnlyWhileUnused() throws {
        let url = try folder()
        var store = store(at: url)
        let custom = try XCTUnwrap(store.addCustomExercise(name: "Fictional sled push", primaryMuscle: .legs,
                                                           convention: .machineDisplay))
        XCTAssertTrue(store.isCustomExercise(id: custom.id))
        XCTAssertFalse(store.isCustomExercise(id: "barbell-squat"))
        XCTAssertFalse(store.isExerciseInUse(id: custom.id))
        XCTAssertFalse(store.deleteCustomExercise(id: "barbell-squat"))
        XCTAssertEqual(store.lastError, .invalidAction)
        XCTAssertNotNil(store.definition(id: "barbell-squat"))

        clock.date = utc("2025-06-01T09:00:00Z")
        start(store, muscles: [.legs])
        XCTAssertTrue(store.addExercise(id: custom.id))
        XCTAssertTrue(store.isExerciseInUse(id: custom.id))
        store.clearError()
        XCTAssertFalse(store.deleteCustomExercise(id: custom.id))
        XCTAssertEqual(store.lastError, .invalidAction)
        XCTAssertTrue(store.startSet())
        clock.advance(40)
        XCTAssertTrue(store.completeSet())
        XCTAssertTrue(store.setWeight(40))
        let used = finish(store)
        XCTAssertTrue(store.isExerciseInUse(id: custom.id))
        XCTAssertFalse(store.deleteCustomExercise(id: custom.id))
        XCTAssertTrue(store.isCustomExercise(id: custom.id))

        XCTAssertTrue(store.deleteSession(id: used))
        XCTAssertFalse(store.isExerciseInUse(id: custom.id))
        XCTAssertTrue(store.deleteCustomExercise(id: custom.id))
        XCTAssertFalse(store.isCustomExercise(id: custom.id))
        XCTAssertNil(store.definition(id: custom.id))
        XCTAssertFalse(store.searchExercises("sled push", muscles: [.legs]).contains { $0.id == custom.id })
        XCTAssertFalse(store.deleteCustomExercise(id: custom.id))
        store = self.store(at: url)
        XCTAssertNil(store.lastError)
        XCTAssertFalse(store.isCustomExercise(id: custom.id))
    }

    func testDemoLibraryIsValidAndShowsASuggestionAndANewBest() throws {
        let cal = calendar() // UTC, weeks from Monday; the clock reads Sunday 15 June 2025.
        let now = clock.date
        let library = DemoLibrary.make(now: now, calendar: cal)
        XCTAssertNoThrow(try WorkoutStore.validateLibrary(library))
        XCTAssertEqual(library.sessions.count, 10)
        XCTAssertEqual(library.sessions, DemoLibrary.make(now: now, calendar: cal).sessions)
        XCTAssertTrue(library.sessions.allSatisfy { $0.startedAt < cal.startOfDay(for: now) })
        XCTAssertTrue(library.sessions.allSatisfy { $0.startedAt >= cal.startOfDay(for: now).addingTimeInterval(-35 * 86_400) })
        for set in library.sessions.flatMap(\.completedSets) {
            let exertion = try XCTUnwrap(set.completedAt).timeIntervalSince(try XCTUnwrap(set.startedAt))
            let rest = try XCTUnwrap(set.restEndedAt).timeIntervalSince(try XCTUnwrap(set.completedAt))
            XCTAssertTrue((35...60).contains(exertion))
            XCTAssertTrue((75...150).contains(rest))
        }

        let url = try folder()
        try DemoLibrary.data(now: now, calendar: cal).write(to: url.appendingPathComponent("library.json"))
        let store = store(at: url)
        XCTAssertNil(store.lastError)
        XCTAssertFalse(store.unreadable)
        XCTAssertEqual(store.sessions.count, 10)
        XCTAssertEqual(store.incrementalCount, 2)
        XCTAssertTrue(store.sessions.contains { $0.post.recovery })
        XCTAssertTrue(store.sessions.contains { !$0.post.note.isEmpty })
        let suggestion = try XCTUnwrap(store.suggestedCombination(now: now, calendar: cal))
        XCTAssertEqual(suggestion.muscles, [.legs])
        let chest = try XCTUnwrap(store.sessions.first { Set($0.pre.muscles) == [.chest, .triceps] })
        XCTAssertTrue(store.personalBests(in: chest).contains { $0.exerciseID == "barbell-bench-press" })
        XCTAssertEqual(store.weekActivity(now: now, calendar: cal).map(\.workouts).reduce(0, +), 2)
    }
}

extension WorkoutCoreTests {
    private func snapshot(_ phone: WorkoutStore) -> WristWorkout {
        let exercise = phone.active?.currentExercise
        return WristWorkout(version: phone.state.watchVersion, receipt: phone.state.watchReceipt,
                            sessionID: phone.active?.id, startedAt: phone.active?.startedAt,
                            exercise: exercise, maximum: exercise.flatMap {
                                phone.workingMaximum(exerciseID: $0.exerciseID, excluding: $0.currentSet?.id)
                            }, record: phone.latestRecord, lastDiscardedWorkout: phone.state.lastDiscardedWorkout)
    }

    func testWatchOfflineTimingPartialAcknowledgementAndDuplicateAfterRelaunch() throws {
        let url = try folder()
        var phone = store(at: url)
        start(phone)
        XCTAssertTrue(phone.addExercise(id: "barbell-bench-press"))
        var watch = WristReplica()
        XCTAssertFalse(watch.receive(snapshot(phone)))
        try watch.enqueue(.weight(WristAdjustment.kilograms(from: 59.5, ticks: 1)), at: clock.date)
        try watch.enqueue(.reps(9), at: clock.date)
        try watch.enqueue(.start, at: clock.date)
        let prefix = try XCTUnwrap(watch.batch)
        clock.advance(35)
        let completed = clock.date
        try watch.enqueue(.complete, at: completed)
        XCTAssertEqual(watch.visible.phaseStart, completed)
        clock.advance(80)
        try watch.enqueue(.next, at: clock.date)
        let next = clock.date
        watch = try JSONDecoder().decode(WristReplica.self, from: JSONEncoder().encode(watch))
        let cumulative = try XCTUnwrap(watch.batch)
        clock.advance(12)
        try phone.receiveWatch(prefix)
        let partial = snapshot(phone)
        XCTAssertFalse(watch.receive(partial))
        XCTAssertEqual(watch.pending.count, 2)
        XCTAssertEqual(watch.visible.phaseStart, next)
        let suffix = try XCTUnwrap(watch.batch)
        try phone.receiveWatch(cumulative)
        let version = phone.state.watchVersion
        phone = store(at: url)
        try phone.receiveWatch(prefix)
        try phone.receiveWatch(suffix)
        try phone.receiveWatch(cumulative)
        XCTAssertEqual(phone.state.watchVersion, version)
        XCTAssertFalse(watch.receive(snapshot(phone)))
        XCTAssertFalse(watch.receive(partial))
        XCTAssertNil(watch.batch)
        XCTAssertEqual(watch.visible.set?.startedAt, next)
        XCTAssertEqual(watch.visible.set?.weightKg, 60)
        XCTAssertEqual(watch.visible.set?.reps, 9)
        XCTAssertEqual(phone.active?.currentExercise?.sets.first?.completedAt, completed)
        XCTAssertEqual(phone.active?.currentExercise?.sets.first?.restEndedAt, next)
        try watch.enqueue(.finishWorkout, at: clock.date)
        let finish = try XCTUnwrap(watch.batch)
        try phone.receiveWatch(finish)
        try phone.receiveWatch(finish)
        XCTAssertFalse(watch.receive(snapshot(phone)))
        XCTAssertNil(watch.visible.sessionID)
        XCTAssertNil(watch.batch)
        XCTAssertEqual(phone.sessions.count, 1)
        XCTAssertEqual(phone.sessions.first?.completedSets.count, 1)
        XCTAssertEqual(phone.sessions.first?.id, phone.pendingReflectionID)
    }

    func testWatchConflictingPhoneEditWinsAndMalformedBatchIsAtomic() throws {
        let phone = store(at: try folder())
        start(phone)
        XCTAssertTrue(phone.addExercise(id: "barbell-bench-press"))
        var watch = WristReplica()
        XCTAssertFalse(watch.receive(snapshot(phone)))
        try watch.enqueue(.start, at: clock.date)
        try watch.enqueue(.complete, at: clock.date)
        let stale = try XCTUnwrap(watch.batch)
        XCTAssertTrue(phone.setWeight(55))
        try phone.receiveWatch(stale)
        XCTAssertTrue(watch.receive(snapshot(phone)))
        XCTAssertNil(watch.batch)
        XCTAssertEqual(watch.visible.set?.weightKg, 55)
        XCTAssertEqual(watch.visible.set?.status, .planned)
        try watch.enqueue(.start, at: clock.date)
        let current = try XCTUnwrap(watch.batch)
        let invalid = WristCommand(setID: watch.visible.set?.id, action: .reps(0), at: clock.date)
        XCTAssertThrowsError(try phone.receiveWatch(WristBatch(sessionID: current.sessionID, base: current.base,
                                                               commands: current.commands + [invalid])))
        XCTAssertEqual(phone.active?.currentExercise?.currentSet?.status, .planned)
        XCTAssertEqual(phone.state.watchVersion, current.base)
        _ = finish(phone)
        start(phone)
        try phone.receiveWatch(current)
        XCTAssertTrue(watch.receive(snapshot(phone)))
        XCTAssertNil(watch.visible.set)
    }

    func testWatchConsecutiveOfflineRecordsMatchPhoneAndClosingRestCounts() throws {
        let phone = store(at: try folder())
        start(phone)
        XCTAssertTrue(phone.addExercise(id: "barbell-bench-press"))
        XCTAssertTrue(phone.setWeight(50))
        XCTAssertTrue(phone.startSet())
        var watch = WristReplica()
        XCTAssertFalse(watch.receive(snapshot(phone)))
        try watch.enqueue(.complete, at: clock.date)
        XCTAssertNil(watch.visible.record)
        for kg in [50.1, 50.2, 50.2] {
            clock.advance(15)
            try watch.enqueue(.next, at: clock.date)
            let previous = watch.visible.maximum
            try watch.enqueue(.weight(kg), at: clock.date)
            clock.advance(30)
            try watch.enqueue(.complete, at: clock.date)
            let record = watch.visible.record
            XCTAssertEqual(record != nil, previous != kg)
            try phone.receiveWatch(XCTUnwrap(watch.batch))
            XCTAssertEqual(phone.latestRecord?.id, record?.id)
            XCTAssertFalse(watch.receive(snapshot(phone)))
        }
        XCTAssertFalse(watch.visible.hasNext)
        try watch.enqueue(.finishExercise, at: clock.date)
        try watch.enqueue(.finishWorkout, at: clock.date)
        try phone.receiveWatch(XCTUnwrap(watch.batch))
        XCTAssertEqual(phone.sessions.first?.completedSets.count, 4)
        XCTAssertEqual(WristAdjustment.kilograms(from: 50.2, ticks: -1), 49.7)
        XCTAssertEqual(WristAdjustment.kilograms(from: 45.359237, ticks: 1), 45.859237, accuracy: 1e-12)
    }

    func testRecordingFollowsWorkoutAcrossExercisesFinishAndDiscard() throws {
        let url = try folder()
        let phone = store(at: url)
        start(phone)
        let id = try XCTUnwrap(phone.active?.id)
        XCTAssertTrue(phone.addExercise(id: "barbell-bench-press"))
        XCTAssertTrue(phone.finishExercise())
        XCTAssertEqual(snapshot(phone).recordingAction(for: id), .keep)
        var watch = WristReplica()
        XCTAssertFalse(watch.receive(snapshot(phone)))
        try watch.enqueue(.finishWorkout, at: clock.date)
        XCTAssertEqual(watch.visible.recordingAction(for: id), .save)
        try phone.receiveWatch(XCTUnwrap(watch.batch))
        XCTAssertEqual(snapshot(phone).recordingAction(for: id), .save)
        XCTAssertTrue(phone.dismissReflection())
        start(phone)
        let other = try XCTUnwrap(phone.active?.id)
        XCTAssertTrue(phone.discardWorkout())
        let restored = store(at: url)
        XCTAssertEqual(snapshot(restored).recordingAction(for: other), .discard)
        XCTAssertEqual(snapshot(restored).recordingAction(for: id), .save)
    }

    func testWatchClockKeepsSecondsAcrossMinuteAndHourBoundaries() {
        for (offset, expected) in [(-1, "0:00"), (9, "0:09"), (59, "0:59"), (60, "1:00"),
                                   (61, "1:01"), (3599, "59:59"), (3601, "1:00:01")] {
            XCTAssertEqual(TrainingClock.text(Double(offset)), expected)
        }
        XCTAssertEqual(WristAdjustment.kilograms(from: -0.25, ticks: 1), 0.25)
    }

    func testRestCorrectionsAndNewWorkingMaximumOnEitherDevice() throws {
        let phone = store(at: try folder())
        let exercise = "barbell-bench-press"
        start(phone)
        XCTAssertTrue(phone.addExercise(id: exercise))
        XCTAssertTrue(phone.setWeight(40))
        XCTAssertTrue(phone.setReps(16))
        XCTAssertTrue(phone.startSet())
        XCTAssertTrue(phone.completeSet())
        _ = finish(phone)
        clock.advance(60)
        start(phone)
        XCTAssertTrue(phone.addExercise(id: exercise))
        XCTAssertTrue(phone.setWarmup(true))
        XCTAssertTrue(phone.setWeight(35))
        XCTAssertTrue(phone.setReps(12))
        XCTAssertTrue(phone.startSet())
        XCTAssertTrue(phone.completeSet())
        XCTAssertNil(phone.latestRecord)
        XCTAssertTrue(phone.startNextSet())
        XCTAssertTrue(phone.completeSet())
        XCTAssertNil(phone.latestRecord)
        clock.advance(30)
        phone.weightEditorSetID = phone.active?.currentExercise?.currentSet?.id
        XCTAssertTrue(phone.setWeight(42))
        XCTAssertNil(snapshot(phone).record)
        XCTAssertTrue(phone.setWeight(45))
        XCTAssertNil(phone.latestRecord)
        phone.weightEditorSetID = nil
        let first = try XCTUnwrap(phone.latestRecord)
        XCTAssertEqual(first.weightKg, 45)
        XCTAssertTrue(phone.setReps(10))
        XCTAssertEqual(phone.latestRecord?.id, first.id)
        XCTAssertTrue(phone.startNextSet())
        var watch = WristReplica()
        XCTAssertFalse(watch.receive(snapshot(phone)))
        try watch.enqueue(.complete, at: clock.date)
        XCTAssertNil(watch.visible.record)
        try phone.receiveWatch(XCTUnwrap(watch.batch))
        XCTAssertFalse(watch.receive(snapshot(phone)))
        clock.advance(25)
        try watch.enqueue(.weight(50), at: clock.date)
        let second = try XCTUnwrap(watch.visible.record)
        XCTAssertNotEqual(second.id, first.id)
        try phone.receiveWatch(XCTUnwrap(watch.batch))
        XCTAssertEqual(phone.latestRecord, second)
        XCTAssertFalse(watch.receive(snapshot(phone)))
        try watch.enqueue(.next, at: clock.date)
        try watch.enqueue(.complete, at: clock.date)
        XCTAssertNil(watch.visible.record)
        try phone.receiveWatch(XCTUnwrap(watch.batch))
        XCTAssertNil(phone.latestRecord)
    }

    func testWatchMissingLoadAndWarmup() throws {
        let phone = store(at: try folder())
        start(phone)
        XCTAssertTrue(phone.addExercise(id: "barbell-bench-press"))
        XCTAssertTrue(phone.setWarmup(true))
        var watch = WristReplica()
        var state = snapshot(phone)
        state.maximum = 20
        XCTAssertFalse(watch.receive(state))
        try watch.enqueue(.weight(25), at: clock.date)
        try watch.enqueue(.start, at: clock.date)
        try watch.enqueue(.complete, at: clock.date)
        XCTAssertNil(watch.visible.record)
        try watch.enqueue(.weight(nil), at: clock.date)
        XCTAssertThrowsError(try watch.enqueue(.next, at: clock.date))
        XCTAssertThrowsError(try watch.enqueue(.finishWorkout, at: clock.date))
        try watch.enqueue(.weight(-1), at: clock.date)
        try watch.enqueue(.next, at: clock.date)
        XCTAssertEqual(watch.visible.maximum, 20)
    }
}

extension WorkoutCoreTests {
    func testPreWatchLibraryAndExportKeepSyncMetadataLocal() throws {
        let url = try folder()
        let original = store(at: url)
        start(original)
        XCTAssertTrue(original.addExercise(id: "barbell-bench-press"))
        let file = url.appendingPathComponent("library.json")
        var legacy = try object(Data(contentsOf: file))
        legacy.removeValue(forKey: "watchVersion")
        legacy.removeValue(forKey: "watchReceipt")
        try JSONSerialization.data(withJSONObject: legacy).write(to: file)
        let phone = store(at: url)
        XCTAssertEqual(phone.active, original.active)
        XCTAssertEqual(phone.state.watchVersion, 0)
        var watch = WristReplica()
        let bytes = try JSONEncoder().encode(snapshot(phone))
        XCTAssertFalse(watch.receive(try JSONDecoder().decode(WristWorkout.self, from: bytes)))
        try watch.enqueue(.weight(45.359237), at: clock.date)
        try watch.enqueue(.start, at: clock.date.addingTimeInterval(-100))
        try watch.enqueue(.complete, at: clock.date.addingTimeInterval(100))
        try watch.enqueue(.finishWorkout, at: clock.date.addingTimeInterval(100))
        clock.advance(10)
        let request = try JSONEncoder().encode(XCTUnwrap(watch.batch))
        try phone.receiveWatch(JSONDecoder().decode(WristBatch.self, from: request))
        let set = try XCTUnwrap(phone.sessions.first?.completedSets.first)
        XCTAssertEqual(set.startedAt, original.active?.startedAt)
        XCTAssertEqual(set.completedAt, clock.date)
        XCTAssertEqual(set.weightKg, 45.359237)
        XCTAssertNotNil(phone.state.watchReceipt)
        let exported = String(decoding: try phone.prepareExport(.full).data, as: UTF8.self)
        XCTAssertFalse(exported.contains("watchReceipt"))
        XCTAssertFalse(exported.contains("watchVersion"))
        XCTAssertFalse(exported.contains("lastDiscardedWorkout"))
        XCTAssertFalse(store(at: url).unreadable)
    }
}
