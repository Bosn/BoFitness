import Foundation

private struct ClipboardWorkout: Encodable {
    let schemaVersion = 1
    let documentType = "boFitWorkout"
    let status = "completed"
    let weightUnit = "kg"
    let durationUnit = "s"
    let completedSetCount: Int
    let skippedSetCount: Int
    let exerciseDefinitions: [ClipboardExercise]
    let workout: WorkoutSession
}

private struct ClipboardExercise: Encodable {
    let id: String
    let names: [String: String]
    let primaryMuscle: Muscle
    let secondaryMuscles: [Muscle]
    let weightConvention: WeightConvention

    init(_ definition: ExerciseDefinition) {
        id = definition.id
        names = definition.names
        primaryMuscle = definition.primaryMuscle
        secondaryMuscles = definition.secondaryMuscles
        weightConvention = definition.convention
    }
}

extension WorkoutStore {
    func workoutClipboardText(sessionID: UUID) throws -> String {
        guard !unreadable else { throw WorkoutError.storage }
        // Resolve from the current library so a just-edited reflection is included.
        guard let workout = state.sessions.first(where: { $0.id == sessionID }), workout.endedAt != nil else {
            throw WorkoutError.invalidAction
        }
        let exerciseIDs = Set(workout.exercises.map(\.exerciseID))
        let definitions = catalog.filter { exerciseIDs.contains($0.id) }.map(ClipboardExercise.init)
        let sets = workout.exercises.flatMap(\.sets)
        let document = ClipboardWorkout(completedSetCount: workout.completedSets.count,
                                        skippedSetCount: sets.filter { $0.status == .skipped }.count,
                                        exerciseDefinitions: definitions, workout: workout)
        let encoder = WorkoutJSON.encoder(forExport: true)
        encoder.userInfo[.includeSkippedSlots] = true
        let data = try encoder.encode(document)
        return String(decoding: data, as: UTF8.self)
    }
}
