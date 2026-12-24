import Foundation

enum IdleThreshold: Int, CaseIterable, Identifiable {
    case off = 0
    case five = 5
    case ten = 10
    case fifteen = 15
    case thirty = 30

    private static let key = "TimePocket.idleThresholdMinutes"
    var id: Int { rawValue }
    var seconds: TimeInterval? { rawValue > 0 ? TimeInterval(rawValue * 60) : nil }

    static func read(from defaults: UserDefaults = .standard) -> Self {
        guard defaults.object(forKey: key) != nil else { return .ten }
        return Self(rawValue: defaults.integer(forKey: key)) ?? .ten
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(rawValue, forKey: Self.key)
    }

    func label(in language: AppLanguage = .current) -> String {
        switch self {
        case .off: return language.choose("Off", "끔")
        case .five: return language.choose("After 5 min", "5분 후")
        case .ten: return language.choose("After 10 min", "10분 후")
        case .fifteen: return language.choose("After 15 min", "15분 후")
        case .thirty: return language.choose("After 30 min", "30분 후")
        }
    }
}

struct IdleNotice: Equatable {
    let since: Date
    let returnedAt: Date
    var awaySeconds: TimeInterval { max(0, returnedAt.timeIntervalSince(since)) }
}
