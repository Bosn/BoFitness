import Foundation
#if SWIFT_PACKAGE
import BoFitWeeklyWidgetData
#endif

/// Only this small, typed set of operations can cross from the watch to the phone.
enum WristAction: Codable, Equatable {
    case start, complete, next, finishExercise, finishWorkout
    case weight(Double?), reps(Int)
}

struct WristCommand: Codable, Identifiable, Equatable {
    var id = UUID()
    let setID: UUID?
    let action: WristAction
    let at: Date
}

struct WristBatch: Codable {
    let sessionID: UUID
    let base: Int
    let commands: [WristCommand]

    /// A live message and a background delivery can overlap or arrive in either order.
    func remaining(version: Int, receipt: UUID?) -> ArraySlice<WristCommand>? {
        if version == base { return commands[...] }
        guard version > base, let receipt, let index = commands.firstIndex(where: { $0.id == receipt }) else {
            return nil
        }
        return commands.dropFirst(index + 1)
    }
}

extension WorkoutExercise {
    /// Both devices use the same phase transitions, validation and carry-forward rules.
    mutating func applySetAction(_ action: WristAction, at now: Date, bodyweight: Bool) throws {
        guard let i = currentSetIndex else { throw WorkoutError.invalidAction }
        switch action {
        case .start:
            guard sets[i].status == .planned else { throw WorkoutError.invalidAction }
            sets[i].status = .lifting
            sets[i].startedAt = now
        case .complete:
            guard sets[i].status == .lifting else { throw WorkoutError.invalidAction }
            sets[i].completedAt = now
            sets[i].status = .resting
        case .next:
            guard sets[i].status == .resting,
                  let next = sets.indices.first(where: { $0 > i && sets[$0].status == .planned }) else {
                throw WorkoutError.invalidAction
            }
            let result = sets[i]
            guard result.reps > 0, bodyweight || result.weightKg != nil else { throw WorkoutError.invalidSet }
            sets[i].status = .completed
            sets[i].restEndedAt = now
            sets[next].weightKg = result.weightKg
            sets[next].reps = result.reps
            sets[next].status = .lifting
            sets[next].startedAt = now
        case .weight(let kg):
            if let kg, !kg.isFinite { throw WorkoutError.invalidSet }
            sets[i].weightKg = kg
            carryForward(from: i)
        case .reps(let reps):
            guard reps > 0 else { throw WorkoutError.invalidSet }
            sets[i].reps = reps
            carryForward(from: i)
        case .finishWorkout, .finishExercise: throw WorkoutError.invalidAction
        }
    }

    mutating func carryForward(from index: Int) {
        let source = sets[index]
        for j in sets.indices where j > index && sets[j].status == .planned {
            sets[j].weightKg = source.weightKg
            sets[j].reps = source.reps
        }
    }
}

/// No workout library, reflections, export ledger or past sessions leave the phone.
struct WristWorkout: Codable, Equatable {
    var version = 0
    var receipt: UUID?
    var sessionID: UUID?
    var startedAt: Date?
    var exercise: WorkoutExercise?
    var name = ""
    var bodyweight = false
    var unit: WeightUnit = .kg
    var language = ""
    var maximum: Double?
    var record: WorkoutSet?
    var lastDiscardedWorkout: UUID?

    enum RecordingAction { case keep, save, discard }

    func recordingAction(for id: UUID) -> RecordingAction {
        if id == sessionID { return .keep }
        return lastDiscardedWorkout == id ? .discard : .save
    }

    var set: WorkoutSet? { exercise?.currentSet }
    var phaseStart: Date? { self.set?.completedAt ?? set?.startedAt ?? startedAt }
    var hasNext: Bool { exercise?.sets.contains { $0.status == .planned } == true }

    mutating func preview(_ command: WristCommand) throws {
        guard sessionID != nil, command.setID == set?.id else { throw WorkoutError.invalidAction }
        record = nil
        switch command.action {
        case .finishExercise, .finishWorkout:
            if set?.status == .resting && set?.weightKg == nil && !bodyweight { throw WorkoutError.invalidSet }
            exercise = nil
            if command.action == .finishWorkout {
                sessionID = nil
                startedAt = nil
            }
        default:
            guard exercise != nil else { throw WorkoutError.invalidAction }
            let previous = self.set
            try exercise?.applySetAction(command.action, at: command.at, bodyweight: bodyweight)
            // An offline next-set action commits the final (possibly corrected) rest values.
            if command.action == .next, let previous, !previous.isWarmup, let kg = previous.weightKg {
                maximum = max(maximum ?? kg, kg)
            }
            // The lifter can enter the actual weight after tapping Complete.
            if let current = self.set, current.status == .resting, !current.isWarmup,
               let kg = current.weightKg, let maximum, kg > maximum {
                record = current
            }
        }
    }
}

/// Persist the last acknowledgement and pending commands together. A new snapshot
/// from an independent phone edit invalidates the entire unacknowledged suffix.
struct WristReplica: Codable {
    private(set) var confirmed = WristWorkout()
    private(set) var pending: [WristCommand] = []

    var batch: WristBatch? {
        guard let id = confirmed.sessionID, !pending.isEmpty else { return nil }
        return WristBatch(sessionID: id, base: confirmed.version, commands: pending)
    }

    var visible: WristWorkout {
        var result = confirmed
        for command in pending { try? result.preview(command) }
        return result
    }

    mutating func enqueue(_ action: WristAction, at date: Date) throws {
        var current = visible
        let command = WristCommand(setID: current.set?.id, action: action, at: date)
        try current.preview(command)
        pending.append(command)
    }

    /// Returns true when phone edits supersede outstanding actions.
    mutating func receive(_ update: WristWorkout) -> Bool {
        guard update.version >= confirmed.version else { return false }
        var conflict = false
        if let batch {
            if let suffix = batch.remaining(version: update.version, receipt: update.receipt),
               suffix.isEmpty || update.sessionID == batch.sessionID {
                pending = Array(suffix)
            } else {
                pending = []
                conflict = true
            }
        }
        confirmed = update
        return conflict
    }
}

/// Elapsed time as m:ss, or h:mm:ss from one hour.
enum TrainingClock {
    static func text(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let hours = total / 3600
        let mins = (total / 60) % 60
        let secs = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, mins, secs)
            : String(format: "%d:%02d", mins, secs)
    }
}

enum WristAdjustment {
    static func kilograms(from initial: Double, ticks: Int) -> Double {
        guard ticks != 0, let value = Decimal(string: String(initial), locale: Locale(identifier: "en_US_POSIX")) else {
            return initial
        }
        return NSDecimalNumber(decimal: value + Decimal(ticks) / 2).doubleValue
    }
}
