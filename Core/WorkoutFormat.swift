import Foundation

enum WorkoutFormat {
    static let storeVersion = 2
    static let exportVersion = 2

    enum Document: String { case library = "boFitLibrary", archive = "boFitExport" }
    struct Decoded<Value> {
        let value: Value
        let originalVersion: Int
    }
    private struct Header: Decodable { let schemaVersion: Int; let documentType: String? }

    // Both import and local launch take this route before decoding any records.
    static func decode<Value: Decodable>(_ type: Value.Type, from data: Data, as document: Document) throws -> Decoded<Value> {
        let decoder = WorkoutJSON.decoder()
        let header = try decoder.decode(Header.self, from: data)
        let current = document == .library ? storeVersion : exportVersion
        guard (1...current).contains(header.schemaVersion) else { throw WorkoutError.unsupportedVersion }
        guard header.documentType == document.rawValue || (header.schemaVersion == 1 && header.documentType == nil) else {
            throw WorkoutError.invalidImport
        }
        if header.schemaVersion == current {
            return Decoded(value: try decoder.decode(type, from: data), originalVersion: header.schemaVersion)
        }
        // v2 identifies a private library separately from an exchange file.
        guard var fields = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw WorkoutError.invalidImport
        }
        fields["schemaVersion"] = current
        fields["documentType"] = document.rawValue
        let upgraded = try JSONSerialization.data(withJSONObject: fields)
        return Decoded(value: try decoder.decode(type, from: upgraded), originalVersion: header.schemaVersion)
    }
}

struct ExportDateRange {
    let start: Date
    let end: Date
    let timeZone: TimeZone

    init(start: Date, end: Date, timeZone: TimeZone = .current) {
        self.start = start
        self.end = end
        self.timeZone = timeZone
    }

    fileprivate var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    func interval() throws -> Range<Date> {
        let calendar = self.calendar
        let first = calendar.startOfDay(for: start), last = calendar.startOfDay(for: end)
        guard first <= last, let exclusiveEnd = calendar.date(byAdding: .day, value: 1, to: last) else {
            throw WorkoutError.invalidDateRange
        }
        return first..<calendar.startOfDay(for: exclusiveEnd)
    }

    func contains(_ date: Date) -> Bool {
        (try? interval().contains(date)) == true
    }

    func metadata() -> ExportedDates {
        let format = Self.formatter(zone: timeZone)
        return ExportedDates(startDate: format.string(from: start), endDate: format.string(from: end),
                             timeZoneID: timeZone.identifier)
    }

    fileprivate static func formatter(zone: TimeZone) -> DateFormatter {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.calendar = Calendar(identifier: .gregorian)
        format.timeZone = zone
        format.dateFormat = "yyyy-MM-dd"
        // On a date that starts at 01:00, midnight does not exist. The archive
        // reader verifies the resulting calendar date against the original text.
        format.isLenient = true
        return format
    }
}

struct ExportedDates: Codable {
    let startDate: String
    let endDate: String
    let timeZoneID: String

    func interval() throws -> Range<Date> {
        guard let zone = TimeZone(identifier: timeZoneID) else { throw WorkoutError.invalidImport }
        let format = ExportDateRange.formatter(zone: zone)
        guard let first = format.date(from: startDate), let last = format.date(from: endDate),
              format.string(from: first) == startDate, format.string(from: last) == endDate else {
            throw WorkoutError.invalidImport
        }
        let calendar = ExportDateRange(start: first, end: last, timeZone: zone).calendar
        let start = calendar.startOfDay(for: first), end = calendar.startOfDay(for: last)
        guard start <= end, let next = calendar.date(byAdding: .day, value: 1, to: end) else {
            throw WorkoutError.invalidImport
        }
        // Format 2 exports created by 0.1 used this end boundary. Some include
        // a valid session from the next day's first hour after a skipped midnight.
        // Retain those archived sessions on import; newly selected ranges end
        // at the actual start of the following day.
        return start..<next
    }
}
