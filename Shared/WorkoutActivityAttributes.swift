import ActivityKit
import Foundation

struct WorkoutActivityAttributes: ActivityAttributes, Equatable {
    struct ContentState: Codable, Hashable {
        enum Phase: String, Codable {
            case workout, lifting, resting
        }

        let phase: Phase
        let phaseStartedAt: Date
        let exerciseName: String?
        let language: String
    }

    let sessionID: UUID
    let sessionStartedAt: Date
}
