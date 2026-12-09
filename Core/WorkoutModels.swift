import Foundation

extension CodingUserInfoKey {
    static let workoutExport = CodingUserInfoKey(rawValue: "workoutExport")!
    static let includeSkippedSlots = CodingUserInfoKey(rawValue: "includeSkippedSlots")!
}

enum Muscle: String, Codable, CaseIterable {
    case chest, triceps, back, biceps, legs, shoulders, core, glutes, calves, forearms
}

enum PreFeeling: String, Codable, CaseIterable {
    case tired, littleTired, normal, great
}

enum PostFeeling: String, Codable, CaseIterable {
    case feltStrong, steady, offDay, exhausted, tooEasy
}

enum Difficulty: String, Codable, CaseIterable {
    case normal, easy, hard, veryEasy, veryHard
}

enum WeightConvention: String, Codable, CaseIterable {
    case perDumbbell, includingBar, machineDisplay, bodyweight, externalLoad
}

enum SetStatus: String, Codable {
    case planned, lifting, resting, completed, skipped
}

enum WorkoutError: String, Error {
    case storage, invalidAction, invalidSet, invalidImport, unsupportedVersion, invalidName, invalidDateRange
}

struct PreWorkout: Codable, Equatable {
    var muscles: [Muscle] = []
    var feeling: PreFeeling?
    var note = ""

    init(muscles: [Muscle] = [], feeling: PreFeeling? = nil, note: String = "") {
        self.muscles = muscles
        self.feeling = feeling
        self.note = note
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        muscles = try fields.decodeIfPresent([Muscle].self, forKey: .muscles) ?? []
        feeling = try fields.decodeIfPresent(PreFeeling.self, forKey: .feeling)
        note = try fields.decodeIfPresent(String.self, forKey: .note) ?? ""
    }
}

struct PostWorkout: Codable, Equatable {
    var feelings: Set<PostFeeling> = []
    var recovery = false
    var note = ""

    init(feelings: Set<PostFeeling> = [], recovery: Bool = false, note: String = "") {
        self.feelings = feelings
        self.recovery = recovery
        self.note = note
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        feelings = try fields.decodeIfPresent(Set<PostFeeling>.self, forKey: .feelings) ?? []
        recovery = try fields.decodeIfPresent(Bool.self, forKey: .recovery) ?? false
        note = try fields.decodeIfPresent(String.self, forKey: .note) ?? ""
    }
}

struct WorkoutTiming: Codable, Equatable {
    var elapsed: TimeInterval = 0
    var exertion: TimeInterval = 0
    var rest: TimeInterval = 0
    var preparation: TimeInterval = 0

    mutating func add(_ other: WorkoutTiming) {
        elapsed += other.elapsed
        exertion += other.exertion
        rest += other.rest
        preparation += other.preparation
    }
}

struct WorkoutSet: Codable, Identifiable, Equatable {
    /// The repetitions of a new set when no earlier set of the exercise gives them.
    static let defaultReps = 12
    var id = UUID()
    var reps = WorkoutSet.defaultReps
    var weightKg: Double?
    var difficulty = Difficulty.normal
    var isWarmup = false
    var status = SetStatus.planned
    var startedAt: Date?
    var completedAt: Date?
    var restEndedAt: Date?
    // Preserves timed exertion if lifting stopped without completing the set.
    var interruptedAt: Date?

    func exertion(at now: Date) -> TimeInterval {
        guard let start = startedAt else { return 0 }
        return max(0, (completedAt ?? interruptedAt ?? now).timeIntervalSince(start))
    }

    func rest(at now: Date) -> TimeInterval {
        guard let start = completedAt else { return 0 }
        return max(0, (restEndedAt ?? now).timeIntervalSince(start))
    }

    var exertionSeconds: TimeInterval { exertion(at: Date()) }
    var restSeconds: TimeInterval { rest(at: Date()) }

    enum CodingKeys: String, CodingKey {
        case id, reps, weightKg, difficulty, isWarmup, status, startedAt, completedAt, restEndedAt, interruptedAt
        case exertionSeconds, restSeconds
    }

    init(weightKg: Double? = nil, reps: Int = WorkoutSet.defaultReps) {
        self.weightKg = weightKg
        self.reps = reps
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        id = try fields.decode(UUID.self, forKey: .id)
        status = try fields.decode(SetStatus.self, forKey: .status)
        if status == .skipped {
            reps = try fields.decodeIfPresent(Int.self, forKey: .reps) ?? 10
            difficulty = try fields.decodeIfPresent(Difficulty.self, forKey: .difficulty) ?? .normal
        } else {
            reps = try fields.decode(Int.self, forKey: .reps)
            difficulty = try fields.decode(Difficulty.self, forKey: .difficulty)
        }
        isWarmup = try fields.decodeIfPresent(Bool.self, forKey: .isWarmup) ?? false
        weightKg = try fields.decodeIfPresent(Double.self, forKey: .weightKg)
        startedAt = try fields.decodeIfPresent(Date.self, forKey: .startedAt)
        completedAt = try fields.decodeIfPresent(Date.self, forKey: .completedAt)
        restEndedAt = try fields.decodeIfPresent(Date.self, forKey: .restEndedAt)
        interruptedAt = try fields.decodeIfPresent(Date.self, forKey: .interruptedAt)
    }

    func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        let exporting = encoder.userInfo[.workoutExport] as? Bool == true
        try fields.encode(id, forKey: .id)
        if !exporting || status != .skipped {
            try fields.encode(reps, forKey: .reps)
            try fields.encodeIfPresent(weightKg, forKey: .weightKg)
            try fields.encode(difficulty, forKey: .difficulty)
        }
        try fields.encode(status, forKey: .status)
        if isWarmup { try fields.encode(true, forKey: .isWarmup) }
        try fields.encodeIfPresent(startedAt, forKey: .startedAt)
        try fields.encodeIfPresent(completedAt, forKey: .completedAt)
        try fields.encodeIfPresent(restEndedAt, forKey: .restEndedAt)
        try fields.encodeIfPresent(interruptedAt, forKey: .interruptedAt)
        if exporting {
            if completedAt != nil || interruptedAt != nil {
                try fields.encode(exertionSeconds, forKey: .exertionSeconds)
            }
            if restEndedAt != nil { try fields.encode(restSeconds, forKey: .restSeconds) }
        }
    }
}

struct WorkoutExercise: Codable, Identifiable, Equatable {
    static let warmupSlotCount = 2
    var id = UUID()
    var exerciseID: String
    var startedAt: Date
    var endedAt: Date?
    var sets: [WorkoutSet]
    var referenceWeight: Double?

    var currentSetIndex: Int? {
        sets.firstIndex { $0.status == .planned || $0.status == .lifting || $0.status == .resting }
    }
    var currentSet: WorkoutSet? { currentSetIndex.map { sets[$0] } }

    func canMarkWarmup(at index: Int) -> Bool {
        index < Self.warmupSlotCount && (sets[index].status == .planned || sets[index].status == .lifting)
    }

    func timing(at now: Date) -> WorkoutTiming {
        let end = endedAt ?? now
        let elapsed = max(0, end.timeIntervalSince(startedAt))
        let exertion = sets.reduce(0) { $0 + $1.exertion(at: end) }
        let rest = sets.reduce(0) { $0 + $1.rest(at: end) }
        return WorkoutTiming(elapsed: elapsed, exertion: exertion, rest: rest,
                             preparation: max(0, elapsed - exertion - rest))
    }

    enum CodingKeys: String, CodingKey {
        case id, exerciseID, startedAt, endedAt, sets, referenceWeight, timingSeconds, uncompletedIntervals
    }
    init(exerciseID: String, startedAt: Date, sets: [WorkoutSet], referenceWeight: Double?) {
        self.exerciseID = exerciseID
        self.startedAt = startedAt
        self.sets = sets
        self.referenceWeight = referenceWeight
    }
    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        id = try fields.decode(UUID.self, forKey: .id)
        exerciseID = try fields.decode(String.self, forKey: .exerciseID)
        startedAt = try fields.decode(Date.self, forKey: .startedAt)
        endedAt = try fields.decodeIfPresent(Date.self, forKey: .endedAt)
        sets = try fields.decode([WorkoutSet].self, forKey: .sets)
        if let intervals = try fields.decodeIfPresent([WorkoutSet].self, forKey: .uncompletedIntervals), !intervals.isEmpty {
            guard intervals.allSatisfy({ $0.status == .skipped && $0.startedAt != nil }),
                  sets.allSatisfy({ $0.status == .completed }) else { throw WorkoutError.invalidImport }
            sets += intervals
            sets.sort {
                if $0.startedAt != $1.startedAt { return ($0.startedAt ?? .distantPast) < ($1.startedAt ?? .distantPast) }
                let leftEnd = $0.restEndedAt ?? $0.interruptedAt ?? .distantPast
                let rightEnd = $1.restEndedAt ?? $1.interruptedAt ?? .distantPast
                return leftEnd < rightEnd
            }
        }
        referenceWeight = try fields.decodeIfPresent(Double.self, forKey: .referenceWeight)
    }
    func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(id, forKey: .id)
        try fields.encode(exerciseID, forKey: .exerciseID)
        try fields.encode(startedAt, forKey: .startedAt)
        try fields.encodeIfPresent(endedAt, forKey: .endedAt)
        let exporting = encoder.userInfo[.workoutExport] as? Bool == true
        if exporting {
            if encoder.userInfo[.includeSkippedSlots] as? Bool == true {
                try fields.encode(sets, forKey: .sets)
            } else {
                try fields.encode(sets.filter { $0.status == .completed }, forKey: .sets)
                let intervals = sets.filter { $0.status == .skipped && $0.startedAt != nil }
                if !intervals.isEmpty { try fields.encode(intervals, forKey: .uncompletedIntervals) }
            }
        } else {
            try fields.encode(sets, forKey: .sets)
            try fields.encodeIfPresent(referenceWeight, forKey: .referenceWeight)
        }
        if exporting, let end = endedAt { try fields.encode(timing(at: end), forKey: .timingSeconds) }
    }
}

struct WorkoutSession: Codable, Identifiable, Equatable {
    var id = UUID()
    var startedAt: Date
    var endedAt: Date?
    var timeZoneID: String
    var pre: PreWorkout
    var post = PostWorkout()
    var exercises: [WorkoutExercise] = []
    var revision = 1
    var currentExercise: WorkoutExercise? { exercises.last.flatMap { $0.endedAt == nil ? $0 : nil } }
    var completedSets: [WorkoutSet] { exercises.flatMap(\.sets).filter { $0.status == .completed } }

    func timing(at now: Date) -> WorkoutTiming {
        let end = endedAt ?? now
        var total = WorkoutTiming()
        for exercise in exercises { total.add(exercise.timing(at: end)) }
        total.elapsed = max(0, end.timeIntervalSince(startedAt))
        total.preparation = max(0, total.elapsed - total.exertion - total.rest)
        return total
    }

    init(startedAt: Date, pre: PreWorkout, timeZoneID: String = TimeZone.current.identifier) {
        self.startedAt = startedAt
        self.pre = pre
        self.timeZoneID = timeZoneID
    }

    enum CodingKeys: String, CodingKey {
        case id, startedAt, endedAt, timeZoneID, muscles, pre, post, exercises, revision, timingSeconds
    }
    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        id = try fields.decode(UUID.self, forKey: .id)
        startedAt = try fields.decode(Date.self, forKey: .startedAt)
        endedAt = try fields.decodeIfPresent(Date.self, forKey: .endedAt)
        timeZoneID = try fields.decode(String.self, forKey: .timeZoneID)
        pre = try fields.decodeIfPresent(PreWorkout.self, forKey: .pre) ?? PreWorkout()
        if let muscles = try fields.decodeIfPresent([Muscle].self, forKey: .muscles) {
            if !pre.muscles.isEmpty && pre.muscles != muscles { throw WorkoutError.invalidImport }
            pre.muscles = muscles
        }
        post = try fields.decodeIfPresent(PostWorkout.self, forKey: .post) ?? PostWorkout()
        exercises = try fields.decode([WorkoutExercise].self, forKey: .exercises)
        revision = try fields.decode(Int.self, forKey: .revision)
    }

    func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(id, forKey: .id)
        try fields.encode(startedAt, forKey: .startedAt)
        try fields.encodeIfPresent(endedAt, forKey: .endedAt)
        try fields.encode(timeZoneID, forKey: .timeZoneID)
        try fields.encode(pre.muscles, forKey: .muscles)
        try fields.encode(pre, forKey: .pre)
        try fields.encode(post, forKey: .post)
        try fields.encode(exercises, forKey: .exercises)
        try fields.encode(revision, forKey: .revision)
        if encoder.userInfo[.workoutExport] as? Bool == true, let end = endedAt {
            try fields.encode(timing(at: end), forKey: .timingSeconds)
        }
    }
}

/// One set of one exercise of one workout, in progress or finished.
struct SetReference: Hashable {
    let sessionID: UUID
    let exerciseID: UUID
    let setID: UUID
}

struct ExercisePerformance {
    let heaviest: WorkoutSet?
    let highestReps: WorkoutSet
}

struct ExerciseHistory {
    let previous: ExercisePerformance
    let allTime: ExercisePerformance
}

struct TrendPoint: Identifiable {
    let sessionID: UUID
    let date: Date
    let set: WorkoutSet
    var id: UUID { sessionID }

    /// Subtract the entered decimal loads before formatting the change in the chart.
    func weightChange(since previous: TrendPoint) -> Double {
        let old = previous.set.weightKg ?? 0
        let new = set.weightKg ?? 0
        let locale = Locale(identifier: "en_US_POSIX")
        if let first = Decimal(string: String(old), locale: locale),
           let last = Decimal(string: String(new), locale: locale) {
            let difference = last - first
            if !difference.isNaN { return NSDecimalNumber(decimal: difference).doubleValue }
        }
        return new - old
    }
}

/// A muscle combination proposed on Train, with the start of its most recent workout.
struct CombinationSuggestion: Equatable {
    let muscles: [Muscle]
    let lastTrained: Date
}

/// The finished workouts that started on one calendar day; `day` is the start of that day.
struct DayActivity: Identifiable, Equatable {
    let day: Date
    let workouts: Int
    let completedSets: Int
    var id: Date { day }
}

/// A workout's best set of an exercise that beats the best set of every earlier workout.
struct PersonalBest: Identifiable, Equatable {
    let exerciseID: String
    let set: WorkoutSet
    let previous: WorkoutSet
    var id: UUID { self.set.id }
}

struct WorkoutSummary {
    let sessions: [WorkoutSession]
    let timing: WorkoutTiming
    let completedSetCount: Int
    let setsByMuscle: [Muscle: Int]
}
