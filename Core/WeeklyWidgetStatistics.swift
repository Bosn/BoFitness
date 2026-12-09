import Foundation
#if SWIFT_PACKAGE
import BoFitWeeklyWidgetData
#endif

extension WorkoutStore {
    func weeklyWidgetData(now: Date = Date()) -> WeeklyWidgetData {
        // Nine elapsed days cover the oldest start of this local week in any
        // time zone, including travel and DST. A known future finish is retained
        // separately so it becomes eligible without requiring another app launch.
        let cutoff = now.addingTimeInterval(-9 * 86_400)
        var earlierBestKg: [String: Double] = [:]
        var retained: [WeeklyWidgetWorkout] = []
        var referenced: Set<String> = []
        for session in state.sessions {
            guard let end = session.endedAt else { continue }
            let old = end < cutoff
            var peaks: [String: WeeklyWidgetPeak] = [:]
            for exercise in session.exercises {
                for set in exercise.sets where set.status == .completed && !set.isWarmup {
                    guard let kg = set.weightKg, let date = set.completedAt else { continue }
                    let id = exercise.exerciseID
                    if old {
                        earlierBestKg[id] = max(earlierBestKg[id] ?? kg, kg)
                    } else if let peak = peaks[id], peak.weightKg > kg || (peak.weightKg == kg && peak.achievedAt <= date) {
                        continue
                    } else {
                        // A repeat at the same load does not set the record again.
                        peaks[id] = WeeklyWidgetPeak(exerciseID: id, weightKg: kg, achievedAt: date)
                    }
                }
            }
            if !old {
                referenced.formUnion(peaks.keys)
                let ordered = peaks.values.sorted { $0.exerciseID < $1.exerciseID }
                retained.append(WeeklyWidgetWorkout(startedAt: session.startedAt, endedAt: end, peaks: ordered))
            }
        }
        let names = Dictionary(uniqueKeysWithValues: catalog.filter { referenced.contains($0.id) }.map { ($0.id, $0.names) })
        return WeeklyWidgetData(workouts: retained, earlierBestKg: earlierBestKg.filter { referenced.contains($0.key) },
                                exerciseNames: names)
    }
}
