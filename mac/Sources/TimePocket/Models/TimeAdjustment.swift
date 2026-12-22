import Foundation

struct TimeAdjustment: Codable, Equatable, Identifiable {
    static let maxDuration: TimeInterval = 86_400

    var id = UUID()
    var project: UUID?
    var date: Date
    var seconds: TimeInterval
    var note: String = ""
    var createdAt: Date = Date()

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
