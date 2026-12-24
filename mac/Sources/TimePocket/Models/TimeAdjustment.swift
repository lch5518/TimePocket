import Foundation

struct TimeAdjustment: Codable, Equatable, Identifiable {
    static let maxDuration: TimeInterval = 86_400

    enum DurationParseResult: Equatable {
        case valid(TimeInterval)
        case zero
        case invalid
        case exceedsLimit
    }

    var id = UUID()
    var project: UUID?
    var date: Date
    var seconds: TimeInterval
    var note: String = ""
    var createdAt: Date = Date()

    /// Parses raw text fields strictly so displayed text can never silently diverge from saved time.
    /// Minutes >= 60 carry into hours (e.g. 0h 90m -> 5400s). Decimals and non-digits are rejected.
    static func parseDuration(hoursText: String, minutesText: String, maxSeconds: TimeInterval = maxDuration) -> DurationParseResult {
        func parseField(_ raw: String) -> Int? {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return 0 }
            guard trimmed.allSatisfy({ $0.isASCII && $0.isNumber }), trimmed.count <= 6,
                  let value = Int(trimmed), value >= 0 else {
                return nil
            }
            return value
        }
        guard let hours = parseField(hoursText), let minutes = parseField(minutesText) else {
            return .invalid
        }
        let totalMinutes = hours * 60 + minutes
        if totalMinutes == 0 { return .zero }
        let totalSeconds = TimeInterval(totalMinutes) * 60
        if totalSeconds > maxSeconds { return .exceedsLimit }
        return .valid(totalSeconds)
    }

    static func validate(_ items: [TimeAdjustment], projectIDs: Set<UUID>, backup: Bool = false, now: Date = Date()) throws {
        var ids = Set<UUID>()
        let epoch = Date(timeIntervalSince1970: 0)
        for item in items {
            guard ids.insert(item.id).inserted else { throw Problem(L10n.invalidFile) }
            guard item.project.map(projectIDs.contains) ?? true else { throw Problem(L10n.invalidFile) }
            guard item.seconds.isFinite, item.seconds != 0, abs(item.seconds) <= maxDuration else {
                throw Problem(L10n.invalidAdjustmentDuration)
            }
            guard item.date >= epoch, !backup || item.date <= now else {
                throw Problem(L10n.invalidAdjustmentDate)
            }
        }
    }
}
