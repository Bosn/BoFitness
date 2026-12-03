import Foundation

enum ExportMode: String, Codable, CaseIterable { case full, incremental, dateRange }

struct PreparedExport {
    let data: Data
    let sessionIDs: Set<UUID>
}

struct ImportSummary: Equatable {
    var inserted = 0
    var updated = 0
    var skipped = 0
}

private struct Archive: Codable {
    let schemaVersion: Int
    let documentType: String
    let mode: ExportMode
    let dateRange: ExportedDates?
    let exportedAt: Date
    let weightUnit: String
    let durationUnit: String
    let exercises: [ExerciseDefinition]
    let sessions: [WorkoutSession]
}

extension WorkoutStore {
    var incrementalCount: Int { state.sessions.filter { !state.exportedSessionIDs.contains($0.id) }.count }

    func prepareExport(_ mode: ExportMode, range: ExportDateRange? = nil) throws -> PreparedExport {
        guard !unreadable else { throw WorkoutError.storage }
        let selected: [WorkoutSession]
        switch mode {
        case .full: selected = sessions
        case .incremental: selected = sessions.filter { !state.exportedSessionIDs.contains($0.id) }
        case .dateRange:
            guard let range else { throw WorkoutError.invalidDateRange }
            let days = try range.interval()
            selected = sessions.filter { days.contains($0.startedAt) }
        }
        let used = Set(selected.flatMap { $0.exercises.map(\.exerciseID) })
        let privateIDs = Set(state.customExercises.map(\.id))
        let definitions = catalog.filter { used.contains($0.id) || (mode == .full && privateIDs.contains($0.id)) }
        let archive = Archive(schemaVersion: WorkoutFormat.exportVersion, documentType: WorkoutFormat.Document.archive.rawValue,
                              mode: mode, dateRange: mode == .dateRange ? range?.metadata() : nil, exportedAt: clock(), weightUnit: "kg",
                              durationUnit: "s", exercises: definitions, sessions: selected)
        let encoder = WorkoutJSON.encoder(forExport: true)
        do { return PreparedExport(data: try encoder.encode(archive), sessionIDs: Set(selected.map(\.id))) }
        catch { throw WorkoutError.storage }
    }

    @discardableResult func confirmExport(_ export: PreparedExport) -> Bool {
        change { library in
            // A workout may have been deleted while its file save was in progress.
            let survivingIDs = export.sessionIDs.intersection(library.sessions.map(\.id))
            library.exportedSessionIDs.formUnion(survivingIDs)
        }
    }

    func importData(_ data: Data) throws -> ImportSummary {
        let archive: Archive
        do {
            archive = try WorkoutFormat.decode(Archive.self, from: data, as: .archive).value
        } catch let error as WorkoutError { throw error }
        catch { throw WorkoutError.invalidImport }

        guard archive.weightUnit == "kg", archive.durationUnit == "s" else { throw WorkoutError.invalidImport }
        if archive.mode == .dateRange {
            guard let selected = try archive.dateRange?.interval(),
                  archive.sessions.allSatisfy({ selected.contains($0.startedAt) }) else { throw WorkoutError.invalidImport }
        } else if archive.dateRange != nil { throw WorkoutError.invalidImport }
        let definitions = try Self.indexDefinitions(archive.exercises)
        var importedIDs: Set<UUID> = []
        for session in archive.sessions {
            guard importedIDs.insert(session.id).inserted, session.id != active?.id else { throw WorkoutError.invalidImport }
            try Self.validate(session, definitions: definitions, finished: true)
        }
        try Self.checkEntryIdentities(in: archive.sessions)
        var result = ImportSummary()
        try save { library in
            var known = Dictionary(uniqueKeysWithValues: catalog.map { ($0.id, $0) })
            let bundledIDs = Set(ExerciseCatalog.bundled.map(\.id))
            for def in archive.exercises {
                if let old = known[def.id] {
                    guard old.primaryMuscle == def.primaryMuscle, old.convention == def.convention,
                          bundledIDs.contains(def.id) || old == def else { throw WorkoutError.invalidImport }
                } else {
                    library.customExercises.append(def)
                    known[def.id] = def
                }
            }
            var index = Dictionary(uniqueKeysWithValues: library.sessions.indices.map { (library.sessions[$0].id, $0) })
            for session in archive.sessions {
                if let i = index[session.id] {
                    if session.revision > library.sessions[i].revision {
                        library.sessions[i] = session
                        result.updated += 1
                    } else { result.skipped += 1 }
                } else {
                    index[session.id] = library.sessions.count
                    library.sessions.append(session)
                    result.inserted += 1
                }
                library.exportedSessionIDs.insert(session.id)
            }
            try Self.checkEntryIdentities(in: library.sessions + [library.active].compactMap { $0 })
        }
        if result.inserted > 0 || result.updated > 0 { finishedWorkoutsDidChange.send() }
        return result
    }

    private static func checkEntryIdentities(in sessions: [WorkoutSession]) throws {
        var exerciseIDs: Set<UUID> = [], setIDs: Set<UUID> = []
        for session in sessions {
            for exercise in session.exercises {
                guard exerciseIDs.insert(exercise.id).inserted else { throw WorkoutError.invalidImport }
                for set in exercise.sets {
                    guard setIDs.insert(set.id).inserted else { throw WorkoutError.invalidImport }
                }
            }
        }
    }

    private static func indexDefinitions(_ exercises: [ExerciseDefinition]) throws -> [String: ExerciseDefinition] {
        var known: [String: ExerciseDefinition] = [:]
        for def in exercises {
            guard !def.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, known[def.id] == nil,
                  ["en", "zh-Hans", "ko", "ja"].allSatisfy({ !(def.names[$0] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
                  def.referenceWeights.allSatisfy({ $0.isFinite }),
                  Set(def.secondaryMuscles).count == def.secondaryMuscles.count,
                  !def.secondaryMuscles.contains(def.primaryMuscle) else { throw WorkoutError.invalidImport }
            known[def.id] = def
        }
        return known
    }

    static func validateLibrary(_ library: WorkoutLibrary) throws {
        guard library.schemaVersion == WorkoutFormat.storeVersion, Set(library.pre.muscles).count == library.pre.muscles.count else {
            throw WorkoutError.storage
        }
        let definitions = try indexDefinitions(ExerciseCatalog.bundled + library.customExercises)
        var ids: Set<UUID> = []
        for session in library.sessions {
            guard ids.insert(session.id).inserted else { throw WorkoutError.storage }
            try validate(session, definitions: definitions, finished: true)
        }
        guard library.exportedSessionIDs.isSubset(of: ids),
              library.pendingReflectionID.map(ids.contains) ?? true else { throw WorkoutError.storage }
        if let active = library.active {
            guard !ids.contains(active.id), library.pendingReflectionID == nil else { throw WorkoutError.storage }
            try validate(active, definitions: definitions, finished: false)
        }
        try checkEntryIdentities(in: library.sessions + [library.active].compactMap { $0 })
    }

    private static func validate(_ session: WorkoutSession, definitions: [String: ExerciseDefinition],
                                 finished: Bool) throws {
        guard (session.endedAt != nil) == finished, session.revision >= 1,
              TimeZone(identifier: session.timeZoneID) != nil,
              !session.pre.muscles.isEmpty, Set(session.pre.muscles).count == session.pre.muscles.count,
              session.endedAt.map({ $0 >= session.startedAt }) ?? true else { throw WorkoutError.invalidImport }
        var previous = session.startedAt
        for (index, exercise) in session.exercises.enumerated() {
            guard let def = definitions[exercise.exerciseID],
                  exercise.startedAt >= previous,
                  exercise.endedAt != nil || (!finished && index == session.exercises.count - 1),
                  exercise.endedAt != nil || !exercise.sets.isEmpty,
                  exercise.referenceWeight.map({ $0.isFinite }) ?? true else { throw WorkoutError.invalidImport }
            let end = exercise.endedAt ?? .distantFuture
            guard end >= exercise.startedAt, session.endedAt.map({ end <= $0 }) ?? true else { throw WorkoutError.invalidImport }
            var boundary = exercise.startedAt
            var foundOpen = false
            for set in exercise.sets {
                guard set.reps > 0,
                      set.weightKg.map({ $0.isFinite }) ?? true else { throw WorkoutError.invalidImport }
                let hasStart = set.startedAt != nil, hasCompletion = set.completedAt != nil
                let hasEnd = set.restEndedAt != nil, interrupted = set.interruptedAt != nil
                switch set.status {
                case .planned:
                    guard exercise.endedAt == nil, !hasStart && !hasCompletion && !hasEnd && !interrupted else {
                        throw WorkoutError.invalidImport
                    }
                    foundOpen = true
                case .lifting, .resting:
                    guard exercise.endedAt == nil, !foundOpen, hasStart, !interrupted, !hasEnd,
                          hasCompletion == (set.status == .resting) else { throw WorkoutError.invalidImport }
                    foundOpen = true
                case .completed:
                    guard !foundOpen, hasStart && hasCompletion && hasEnd && !interrupted,
                          set.weightKg != nil || def.convention == .bodyweight else { throw WorkoutError.invalidImport }
                case .skipped:
                    let valid = (!hasStart && !hasCompletion && !hasEnd && !interrupted) ||
                        (hasStart && !hasCompletion && !hasEnd && interrupted) ||
                        (hasStart && hasCompletion && hasEnd && !interrupted)
                    guard !foundOpen, valid else { throw WorkoutError.invalidImport }
                }
                for stamp in [set.startedAt, set.completedAt, set.restEndedAt, set.interruptedAt].compactMap({ $0 }) {
                    guard stamp >= boundary, stamp <= end else { throw WorkoutError.invalidImport }
                    boundary = stamp
                }
            }
            previous = exercise.endedAt ?? boundary
        }
    }
}
