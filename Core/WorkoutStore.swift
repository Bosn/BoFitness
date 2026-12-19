import Combine
import Foundation

struct WorkoutLibrary: Codable {
    var schemaVersion = WorkoutFormat.storeVersion
    var documentType = WorkoutFormat.Document.library.rawValue
    var watchVersion = 0
    var watchReceipt: UUID?
    var lastDiscardedWorkout: UUID?
    var pre = PreWorkout()
    var active: WorkoutSession?
    var sessions: [WorkoutSession] = []
    var pendingReflectionID: UUID?
    var customExercises: [ExerciseDefinition] = []
    var exportedSessionIDs: Set<UUID> = []

    init() {}

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try fields.decode(Int.self, forKey: .schemaVersion)
        documentType = try fields.decode(String.self, forKey: .documentType)
        watchVersion = try fields.decodeIfPresent(Int.self, forKey: .watchVersion) ?? 0
        watchReceipt = try fields.decodeIfPresent(UUID.self, forKey: .watchReceipt)
        lastDiscardedWorkout = try fields.decodeIfPresent(UUID.self, forKey: .lastDiscardedWorkout)
        pre = try fields.decodeIfPresent(PreWorkout.self, forKey: .pre) ?? PreWorkout()
        active = try fields.decodeIfPresent(WorkoutSession.self, forKey: .active)
        sessions = try fields.decode([WorkoutSession].self, forKey: .sessions)
        pendingReflectionID = try fields.decodeIfPresent(UUID.self, forKey: .pendingReflectionID)
        customExercises = try fields.decodeIfPresent([ExerciseDefinition].self, forKey: .customExercises) ?? []
        exportedSessionIDs = try fields.decodeIfPresent(Set<UUID>.self, forKey: .exportedSessionIDs) ?? []
    }
}

enum WorkoutJSON {
    // ISO 8601 UTC timestamps are portable; the session records the local IANA zone.
    static func encoder(forExport: Bool = false) -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = forExport ? [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes] : [.withoutEscapingSlashes]
        encoder.userInfo[.workoutExport] = forExport
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var single = encoder.singleValueContainer()
            try single.encode(formatter.string(from: date))
        }
        return encoder
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let whole = ISO8601DateFormatter()
        decoder.dateDecodingStrategy = .custom { decoder in
            let raw = try decoder.singleValueContainer().decode(String.self)
            guard let date = fractional.date(from: raw) ?? whole.date(from: raw) else {
                throw WorkoutError.invalidImport
            }
            return date
        }
        return decoder
    }
}

final class WorkoutStore: ObservableObject {
    @Published private(set) var lastError: WorkoutError?
    @Published private(set) var state = WorkoutLibrary()
    // The weight editor autosaves each keystroke. Keep intermediate loads out
    // of record announcements on both devices until the sheet has disappeared.
    @Published var weightEditorSetID: UUID?
    private var recordCandidate: WorkoutSet?
    var latestRecord: WorkoutSet? {
        recordCandidate?.id == weightEditorSetID ? nil : recordCandidate
    }
    let finishedWorkoutsDidChange = PassthroughSubject<Void, Never>()
    private let file: URL
    private(set) var unreadable = false
    let clock: () -> Date
    private let chooseReference: ([Double]) -> Double?

    var pre: PreWorkout { state.pre }
    var active: WorkoutSession? { state.active }
    var pendingReflectionID: UUID? { state.pendingReflectionID }
    var sessions: [WorkoutSession] {
        state.sessions.sorted {
            let lhs = $0.endedAt ?? $0.startedAt, rhs = $1.endedAt ?? $1.startedAt
            return lhs == rhs ? $0.id.uuidString < $1.id.uuidString : lhs > rhs
        }
    }
    var catalog: [ExerciseDefinition] { ExerciseCatalog.bundled + state.customExercises }

    init(directory: URL? = nil, clock: @escaping () -> Date = Date.init,
         chooseReference: @escaping ([Double]) -> Double? = { $0.randomElement() }) {
        let defaultLocation = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BoFit", isDirectory: true)
        self.file = (directory ?? defaultLocation).appendingPathComponent("library.json")
        // Preserve the instant's calendar day in the millisecond-precision JSON,
        // including the final fraction of a millisecond before local midnight.
        self.clock = {
            Date(timeIntervalSince1970: floor(clock().timeIntervalSince1970 * 1_000) / 1_000)
        }
        self.chooseReference = chooseReference
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError {
            // First launch. Create the directory only on the first successful mutation.
            return
        } catch {
            unreadable = true
            lastError = .storage
            return
        }
        do {
            let restored = try WorkoutFormat.decode(WorkoutLibrary.self, from: data, as: .library)
            try Self.validateLibrary(restored.value)
            if restored.originalVersion < WorkoutFormat.storeVersion {
                let folder = file.deletingLastPathComponent()
                var backup = folder.appendingPathComponent("library.v\(restored.originalVersion).backup.json")
                if FileManager.default.fileExists(atPath: backup.path), try Data(contentsOf: backup) != data {
                    backup = folder.appendingPathComponent("library.v\(restored.originalVersion).\(UUID().uuidString).backup.json")
                }
                try data.write(to: backup, options: .atomic)
                try WorkoutJSON.encoder().encode(restored.value).write(to: file, options: .atomic)
            }
            state = restored.value
        } catch {
            unreadable = true
            lastError = (error as? WorkoutError) == .unsupportedVersion ? .unsupportedVersion : .storage
        }
    }

    func clearError() { lastError = nil }
    func definition(id: String) -> ExerciseDefinition? { catalog.first { $0.id == id } }

    func save(_ update: (inout WorkoutLibrary) throws -> Void) throws {
        guard !unreadable else { throw WorkoutError.storage }
        var next = state
        try update(&next)
        if next.active != state.active || next.watchReceipt != state.watchReceipt {
            guard state.watchVersion < Int.max else { throw WorkoutError.invalidAction }
            next.watchVersion = state.watchVersion + 1
            if next.watchReceipt == state.watchReceipt { next.watchReceipt = nil }
        }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try WorkoutJSON.encoder().encode(next).write(to: file, options: .atomic)
        } catch { throw WorkoutError.storage }
        let previous = active?.currentExercise?.currentSet
        state = next
        if let exercise = active?.currentExercise, let set = exercise.currentSet,
           set.status == .resting,
           previous?.status != .resting || previous?.id != set.id || previous?.weightKg != set.weightKg,
           breaksWeightRecord(set, exerciseID: exercise.exerciseID) {
            recordCandidate = set
        } else if active?.currentExercise?.currentSet?.id != previous?.id ||
                    active?.currentExercise?.currentSet?.weightKg != previous?.weightKg {
            recordCandidate = nil
        }
    }

    @discardableResult func change(_ update: (inout WorkoutLibrary) throws -> Void) -> Bool {
        do { try save(update); return true }
        catch { lastError = error as? WorkoutError ?? .storage; return false }
    }

    @discardableResult func setPre(_ value: PreWorkout) -> Bool {
        change { library in
            guard library.active == nil, Set(value.muscles).count == value.muscles.count else {
                throw WorkoutError.invalidAction
            }
            library.pre = value
        }
    }

    @discardableResult func startWorkout() -> Bool {
        change { library in
            guard library.active == nil, library.pendingReflectionID == nil, !library.pre.muscles.isEmpty else {
                throw WorkoutError.invalidAction
            }
            library.active = WorkoutSession(startedAt: clock(), pre: library.pre)
            library.pre = PreWorkout()
        }
    }

    func addCustomExercise(name: String, primaryMuscle: Muscle, convention: WeightConvention) -> ExerciseDefinition? {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { lastError = .invalidName; return nil }
        let custom = ExerciseDefinition(customName: clean, primaryMuscle: primaryMuscle, convention: convention)
        return change { $0.customExercises.append(custom) } ? custom : nil
    }

    private func editSession(_ action: (inout WorkoutSession, Date) throws -> Void) -> Bool {
        change { library in
            guard var session = library.active else { throw WorkoutError.invalidAction }
            // Wall-clock corrections must never create negative intervals on the recorded timeline.
            let now = max(clock(), session.latestBoundary)
            try action(&session, now)
            library.active = session
        }
    }

    private func editExercise(_ action: (inout WorkoutExercise, ExerciseDefinition, Date) throws -> Void) -> Bool {
        editSession { session, now in
            guard let current = session.currentExercise, let definition = definition(id: current.exerciseID) else {
                throw WorkoutError.invalidAction
            }
            try action(&session.exercises[session.exercises.count - 1], definition, now)
        }
    }

    @discardableResult func addExercise(id: String) -> Bool {
        guard let def = definition(id: id) else { lastError = .invalidAction; return false }
        return editSession { session, now in
            try closeExercise(&session, at: now)
            let previous = previousFirstSet(id: id) ?? session.exercises.reversed().lazy
                .filter { $0.exerciseID == id }.flatMap { $0.sets.reversed() }
                .first { $0.status == .completed }
            let reference = previous == nil ? chooseReference(def.referenceWeights) : nil
            let load = previous?.weightKg ?? reference
            let reps = previous?.reps ?? WorkoutSet.defaultReps
            let sets = (0..<4).map { _ in WorkoutSet(weightKg: load, reps: reps) }
            session.exercises.append(WorkoutExercise(exerciseID: id, startedAt: now, sets: sets, referenceWeight: reference))
        }
    }

    private func setAction(_ action: WristAction) -> Bool {
        editExercise { exercise, definition, now in
            try exercise.applySetAction(action, at: now, bodyweight: definition.convention == .bodyweight)
        }
    }

    @discardableResult func startSet() -> Bool { setAction(.start) }

    @discardableResult func completeSet(onWeightRecord: ((WorkoutSet) -> Void)? = nil) -> Bool {
        let saved = setAction(.complete)
        if saved, let latestRecord { onWeightRecord?(latestRecord) }
        return saved
    }

    @discardableResult func setWeight(_ kg: Double?) -> Bool { setAction(.weight(kg)) }
    @discardableResult func setReps(_ reps: Int) -> Bool { setAction(.reps(reps)) }
    @discardableResult func startNextSet() -> Bool { setAction(.next) }

    @discardableResult func setDifficulty(_ difficulty: Difficulty) -> Bool {
        editExercise { exercise, _, _ in
            guard let i = exercise.currentSetIndex else { throw WorkoutError.invalidAction }
            exercise.sets[i].difficulty = difficulty
            exercise.carryForward(from: i)
        }
    }

    @discardableResult func setWarmup(_ isWarmup: Bool) -> Bool {
        editExercise { exercise, _, _ in
            guard let index = exercise.currentSetIndex, exercise.canMarkWarmup(at: index) else {
                throw WorkoutError.invalidAction
            }
            exercise.sets[index].isWarmup = isWarmup
        }
    }

    @discardableResult func addSet() -> Bool {
        editExercise { exercise, _, _ in
            let source = exercise.currentSet ?? exercise.sets.last
            exercise.sets.append(WorkoutSet(weightKg: source?.weightKg, reps: source?.reps ?? WorkoutSet.defaultReps))
        }
    }

    @discardableResult func skipSet() -> Bool {
        editExercise { exercise, _, now in
            guard let i = exercise.currentSetIndex else { throw WorkoutError.invalidAction }
            Self.closeSet(&exercise.sets[i], at: now, count: false)
        }
    }

    // MARK: Corrections

    /// The recorded set `reference` names, in the workout in progress or in a finished workout.
    func recordedSet(_ reference: SetReference) -> WorkoutSet? {
        let session = state.active?.id == reference.sessionID ? state.active
            : state.sessions.first { $0.id == reference.sessionID }
        return session?.exercises.first { $0.id == reference.exerciseID }?.sets.first { $0.id == reference.setID }
    }

    /// Corrects the load of a completed set. Clearing it is allowed only for a bodyweight exercise.
    @discardableResult func correctWeight(_ kg: Double?, of reference: SetReference) -> Bool {
        correctSet(reference) { set in
            if let kg, !kg.isFinite { throw WorkoutError.invalidSet }
            set.weightKg = kg
        }
    }

    /// Corrects the repetitions of a completed set.
    @discardableResult func correctReps(_ reps: Int, of reference: SetReference) -> Bool {
        correctSet(reference) { set in
            guard reps > 0 else { throw WorkoutError.invalidSet }
            set.reps = reps
        }
    }

    // A correction changes only the result of a completed set: never a status, a timestamp or another set.
    // A finished workout records the change as a new revision, as a reflection edit does.
    private func correctSet(_ reference: SetReference, _ edit: (inout WorkoutSet) throws -> Void) -> Bool {
        var finished = false
        let saved = change { library in
            if var active = library.active, active.id == reference.sessionID {
                _ = try correct(&active, reference, edit)
                library.active = active
            } else if let i = library.sessions.firstIndex(where: { $0.id == reference.sessionID }) {
                guard library.sessions[i].revision < Int.max else { throw WorkoutError.invalidAction }
                if try correct(&library.sessions[i], reference, edit) {
                    library.sessions[i].revision += 1
                    finished = true
                }
            } else {
                throw WorkoutError.invalidAction
            }
        }
        if saved && finished { finishedWorkoutsDidChange.send() }
        return saved
    }

    /// Applies `edit` to the completed set `reference` names in `session`; returns whether the set changed.
    private func correct(_ session: inout WorkoutSession, _ reference: SetReference,
                         _ edit: (inout WorkoutSet) throws -> Void) throws -> Bool {
        guard let e = session.exercises.firstIndex(where: { $0.id == reference.exerciseID }),
              let s = session.exercises[e].sets.firstIndex(where: { $0.id == reference.setID }),
              session.exercises[e].sets[s].status == .completed,
              let def = definition(id: session.exercises[e].exerciseID) else { throw WorkoutError.invalidAction }
        var set = session.exercises[e].sets[s]
        try edit(&set)
        guard Self.hasResult(set, def) else { throw WorkoutError.invalidSet }
        guard set != session.exercises[e].sets[s] else { return false }
        session.exercises[e].sets[s] = set
        return true
    }

    private static func hasResult(_ set: WorkoutSet, _ definition: ExerciseDefinition) -> Bool {
        set.reps > 0 && (set.weightKg != nil || definition.convention == .bodyweight)
    }

    private static func closeSet(_ set: inout WorkoutSet, at now: Date, count: Bool) {
        switch set.status {
        case .planned: set.status = .skipped
        case .lifting:
            set.interruptedAt = now
            set.status = .skipped
        case .resting:
            set.restEndedAt = now
            set.status = count ? .completed : .skipped
        case .completed, .skipped: break
        }
    }

    private func closeExercise(_ session: inout WorkoutSession, at now: Date) throws {
        guard var current = session.currentExercise else { return }
        guard let def = definition(id: current.exerciseID) else { throw WorkoutError.invalidAction }
        for i in current.sets.indices {
            let count = Self.hasResult(current.sets[i], def)
            if current.sets[i].status == .resting && !count { throw WorkoutError.invalidSet }
            Self.closeSet(&current.sets[i], at: now, count: count)
        }
        current.endedAt = now
        session.exercises[session.exercises.count - 1] = current
    }

    @discardableResult func finishExercise() -> Bool {
        editSession { session, now in
            guard session.currentExercise != nil else { throw WorkoutError.invalidAction }
            try closeExercise(&session, at: now)
        }
    }

    /// Apply only operations based on this phone's current state. Commit the
    /// receipt with the workout so a delayed duplicate cannot advance twice.
    func receiveWatch(_ batch: WristBatch) throws {
        guard let session = active, session.id == batch.sessionID,
              let commands = batch.remaining(version: state.watchVersion, receipt: state.watchReceipt),
              let last = commands.last else { return }
        let received = clock()
        try save { library in
            var workout = session
            for command in commands {
                guard workout.endedAt == nil, command.setID == workout.currentExercise?.currentSet?.id,
                      command.at.timeIntervalSince1970.isFinite else { throw WorkoutError.invalidAction }
                let normalized = Date(timeIntervalSince1970: floor(command.at.timeIntervalSince1970 * 1000) / 1000)
                let now = max(workout.latestBoundary, min(normalized, received))
                switch command.action {
                case .finishWorkout:
                    try closeExercise(&workout, at: now)
                    workout.endedAt = now
                case .finishExercise:
                    guard workout.currentExercise != nil else { throw WorkoutError.invalidAction }
                    try closeExercise(&workout, at: now)
                default:
                    guard let current = workout.currentExercise, let definition = definition(id: current.exerciseID)
                    else { throw WorkoutError.invalidAction }
                    try workout.exercises[workout.exercises.count - 1].applySetAction(
                        command.action, at: now, bodyweight: definition.convention == .bodyweight)
                }
            }
            library.watchReceipt = last.id
            if workout.endedAt != nil {
                library.sessions.append(workout)
                library.active = nil
                library.pendingReflectionID = workout.id
            } else {
                library.active = workout
            }
        }
        if active == nil { finishedWorkoutsDidChange.send() }
    }

    @discardableResult func finishWorkout() -> Bool {
        let saved = change { library in
            guard var session = library.active else { throw WorkoutError.invalidAction }
            let now = max(clock(), session.latestBoundary)
            try closeExercise(&session, at: now)
            session.endedAt = now
            library.sessions.append(session)
            library.active = nil
            library.pendingReflectionID = session.id
        }
        if saved { finishedWorkoutsDidChange.send() }
        return saved
    }

    @discardableResult func setPost(sessionID: UUID, _ value: PostWorkout) -> Bool {
        guard let session = state.sessions.first(where: { $0.id == sessionID }) else {
            lastError = .invalidAction; return false
        }
        return updateReflections(sessionID: sessionID, pre: session.pre, post: value)
    }

    @discardableResult func updateReflections(sessionID: UUID, pre: PreWorkout, post: PostWorkout) -> Bool {
        change { library in
            guard let i = library.sessions.firstIndex(where: { $0.id == sessionID }),
                  library.sessions[i].pre.muscles == pre.muscles else { throw WorkoutError.invalidAction }
            guard library.sessions[i].pre != pre || library.sessions[i].post != post else { return }
            guard library.sessions[i].revision < Int.max else { throw WorkoutError.invalidAction }
            library.sessions[i].pre = pre
            library.sessions[i].post = post
            library.sessions[i].revision += 1
        }
    }

    @discardableResult func dismissReflection() -> Bool {
        change { $0.pendingReflectionID = nil }
    }

    // The library must keep the ledger and the pending reflection pointing at existing sessions.
    @discardableResult func deleteSession(id: UUID) -> Bool {
        let saved = change { library in
            guard let index = library.sessions.firstIndex(where: { $0.id == id }) else { throw WorkoutError.invalidAction }
            library.sessions.remove(at: index)
            library.exportedSessionIDs.remove(id)
            if library.pendingReflectionID == id { library.pendingReflectionID = nil }
        }
        if saved { finishedWorkoutsDidChange.send() }
        return saved
    }

    @discardableResult func discardWorkout() -> Bool {
        change { library in
            guard let id = library.active?.id else { throw WorkoutError.invalidAction }
            library.lastDiscardedWorkout = id
            library.active = nil
        }
    }

    func isExported(sessionID: UUID) -> Bool { state.exportedSessionIDs.contains(sessionID) }

    func isCustomExercise(id: String) -> Bool { state.customExercises.contains { $0.id == id } }

    func isExerciseInUse(id: String) -> Bool {
        (state.sessions + [state.active].compactMap { $0 }).contains { session in
            session.exercises.contains { $0.exerciseID == id }
        }
    }

    // A session that names a missing definition would make the library unreadable.
    @discardableResult func deleteCustomExercise(id: String) -> Bool {
        change { library in
            let used = (library.sessions + [library.active].compactMap { $0 }).contains { session in
                session.exercises.contains { $0.exerciseID == id }
            }
            guard !used, let index = library.customExercises.firstIndex(where: { $0.id == id }) else {
                throw WorkoutError.invalidAction
            }
            library.customExercises.remove(at: index)
        }
    }
}

private extension WorkoutSession {
    var latestBoundary: Date {
        guard let last = exercises.last else { return startedAt }
        if let end = last.endedAt { return end }
        for set in last.sets.reversed() {
            if let boundary = set.restEndedAt ?? set.interruptedAt ?? set.completedAt ?? set.startedAt { return boundary }
        }
        return last.startedAt
    }
}
