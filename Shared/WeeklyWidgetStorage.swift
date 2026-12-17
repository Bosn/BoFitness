import Foundation

struct WeeklyWidgetSnapshot: Codable, Equatable, Sendable {
    let data: WeeklyWidgetData
    let language: String
    let appearance: String
    let unit: WeightUnit? // Older snapshots are in kg.
}

enum WeeklyWidgetReadResult: Equatable, Sendable {
    case snapshot(WeeklyWidgetSnapshot)
    case missing
    case unavailable
}

/// A disposable projection shared by the app and widget. The private workout library
/// stays in the app's container. Atomic replacement lets readers keep the last complete file.
enum WeeklyWidgetStorage {
    static let kind = "BoFitWeeklyTraining"
    private static let groupIdentifier = "group.com.bosn.BoFit.weekly"

    private static var fileURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupIdentifier)?
            .appendingPathComponent("WeeklyTraining", isDirectory: true)
            .appendingPathComponent("snapshot.json", isDirectory: false)
    }

    static func read() -> WeeklyWidgetReadResult {
        guard let url = fileURL else { return .unavailable }
        do {
            let bytes = try Data(contentsOf: url)
            return .snapshot(try JSONDecoder().decode(WeeklyWidgetSnapshot.self, from: bytes))
        } catch {
            return isMissingFile(error) ? .missing : .unavailable
        }
    }

    @discardableResult
    static func write(_ snapshot: WeeklyWidgetSnapshot) -> Bool {
        guard let url = fileURL else { return false }
        do {
            let bytes = try JSONEncoder().encode(snapshot)
            var directory = url.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            var attributes = URLResourceValues()
            attributes.isExcludedFromBackup = true
            try directory.setResourceValues(attributes)
            try bytes.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return true
        } catch {
            return false
        }
    }

    @discardableResult
    static func remove() -> Bool {
        guard let url = fileURL else { return false }
        do {
            try FileManager.default.removeItem(at: url)
            return true
        } catch {
            return isMissingFile(error)
        }
    }

    private static func isMissingFile(_ error: Error) -> Bool {
        guard let error = error as? CocoaError else { return false }
        return error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile
    }
}
