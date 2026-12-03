import Foundation

/// Fictional workouts for screenshots and interface tests, placed relative to a given moment.
enum DemoLibrary {
    /// One exercise of a demo workout: its load in each rotation cycle and the repetitions of each set.
    private struct Lift {
        let exerciseID: String
        let loads: [Double]
        let reps: [Int]
    }

    /// One workout type of the rotation.
    private struct Plan {
        let muscles: [Muscle]
        let lifts: [Lift]
    }

    private static let rotation: [Plan] = [
        Plan(muscles: [.chest, .triceps], lifts: [
            Lift(exerciseID: "barbell-bench-press", loads: [50, 52.5, 55], reps: [8, 8, 7, 6]),
            Lift(exerciseID: "incline-dumbbell-press", loads: [16, 16, 18], reps: [10, 10, 8]),
            Lift(exerciseID: "triceps-pushdown", loads: [25, 27.5, 27.5], reps: [12, 12, 10])
        ]),
        Plan(muscles: [.back, .biceps], lifts: [
            Lift(exerciseID: "lat-pulldown", loads: [45, 47.5, 50], reps: [10, 10, 9, 8]),
            Lift(exerciseID: "seated-cable-row", loads: [40, 42.5, 42.5], reps: [10, 10, 10]),
            Lift(exerciseID: "dumbbell-curl", loads: [10, 10, 12], reps: [12, 10, 10])
        ]),
        Plan(muscles: [.legs], lifts: [
            Lift(exerciseID: "barbell-squat", loads: [60, 62.5], reps: [8, 8, 6, 6]),
            Lift(exerciseID: "romanian-deadlift", loads: [50, 55], reps: [10, 10, 8]),
            Lift(exerciseID: "leg-curl", loads: [30, 32.5], reps: [12, 12, 10])
        ]),
        Plan(muscles: [.shoulders], lifts: [
            Lift(exerciseID: "dumbbell-shoulder-press", loads: [14, 12], reps: [10, 9, 8, 8]),
            Lift(exerciseID: "lateral-raise", loads: [6, 5], reps: [15, 12, 12]),
            Lift(exerciseID: "face-pull", loads: [20, 17.5], reps: [15, 15, 12])
        ])
    ]

    // Days before today, oldest first; the rotation repeats over them.
    private static let daysAgo = [33, 30, 26, 23, 19, 16, 12, 8, 4, 1]
    private static let feelings: [PreFeeling] = [.normal, .great, .littleTired, .normal]
    private static let recoveryIndex = 7

    static func make(now: Date, calendar: Calendar = .current) -> WorkoutLibrary {
        var counter = 0
        func nextID() -> UUID {
            counter += 1
            let hex = String(counter, radix: 16, uppercase: true)
            let tail = String(repeating: "0", count: max(0, 12 - hex.count)) + hex
            return UUID(uuidString: "D3E0F17A-0000-4000-8000-" + tail) ?? UUID()
        }
        let today = calendar.startOfDay(for: now)
        var library = WorkoutLibrary()
        for (index, offset) in daysAgo.enumerated() {
            let plan = rotation[index % rotation.count]
            let cycle = index / rotation.count
            let recovery = index == recoveryIndex
            let date = calendar.date(byAdding: .day, value: -offset, to: today) ?? today.addingTimeInterval(Double(-offset) * 86_400)
            let day = calendar.startOfDay(for: date)
            let minutes = index % 2 == 0 ? 18 * 60 + 30 : 7 * 60 + 15
            let start = calendar.date(byAdding: .minute, value: minutes, to: day) ?? day.addingTimeInterval(Double(minutes) * 60)
            let pre = PreWorkout(muscles: plan.muscles, feeling: feelings[index % feelings.count])
            var session = WorkoutSession(startedAt: start, pre: pre, timeZoneID: calendar.timeZone.identifier)
            session.id = nextID()
            var cursor = start.addingTimeInterval(90)
            for (position, lift) in plan.lifts.enumerated() {
                let begin = cursor
                // Choosing the exercise and setting up the equipment.
                cursor = cursor.addingTimeInterval(Double(60 + 20 * position))
                let load = lift.loads[min(cycle, lift.loads.count - 1)]
                var sets: [WorkoutSet] = []
                for (number, reps) in lift.reps.enumerated() {
                    var set = WorkoutSet(weightKg: load)
                    set.id = nextID()
                    set.reps = reps
                    set.status = .completed
                    if recovery {
                        set.difficulty = .easy
                    } else if number == lift.reps.count - 1 && cycle > 0 {
                        set.difficulty = .veryHard
                    }
                    let exertion = Double(38 + (number * 7 + position * 5 + index * 3) % 22)
                    let rest = Double(80 + (number * 23 + position * 11 + index * 7) % 70)
                    set.startedAt = cursor
                    cursor = cursor.addingTimeInterval(exertion)
                    set.completedAt = cursor
                    cursor = cursor.addingTimeInterval(rest)
                    set.restEndedAt = cursor
                    sets.append(set)
                }
                var exercise = WorkoutExercise(exerciseID: lift.exerciseID, startedAt: begin, sets: sets, referenceWeight: nil)
                exercise.id = nextID()
                exercise.endedAt = cursor
                session.exercises.append(exercise)
            }
            session.endedAt = cursor.addingTimeInterval(45)
            session.post = reflection(index: index, recovery: recovery)
            if index == 4 {
                session.pre.note = "Slept well. Aiming to add a little weight to the bench."
            }
            library.sessions.append(session)
        }
        library.exportedSessionIDs = Set(library.sessions.dropLast(2).map(\.id))
        return library
    }

    static func data(now: Date, calendar: Calendar = .current) throws -> Data {
        try WorkoutJSON.encoder().encode(make(now: now, calendar: calendar))
    }

    private static func reflection(index: Int, recovery: Bool) -> PostWorkout {
        if recovery {
            return PostWorkout(feelings: [.steady], recovery: true,
                               note: "Light session after a long week. Shoulders feel fresh again.")
        }
        switch index {
        case 4: return PostWorkout(feelings: [.feltStrong], note: "Bench moved well at 52.5 kg. Keep the same warm-up.")
        case 8: return PostWorkout(feelings: [.feltStrong, .steady])
        case 2: return PostWorkout(feelings: [.exhausted])
        default: return PostWorkout(feelings: [.steady])
        }
    }
}
