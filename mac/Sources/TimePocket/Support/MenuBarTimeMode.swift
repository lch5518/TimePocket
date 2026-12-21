import Foundation

/// A device preference, independent of the focus ledger and exported records.
enum MenuBarTimeMode: String, CaseIterable, Identifiable {
    case todayTotal, currentTimer

    private static let key = "TimePocket.menuBarTimeMode"
    var id: Self { self }
    var label: String {
        switch self {
        case .todayTotal: return L10n.todayTotal
        case .currentTimer: return L10n.currentTimer
        }
    }

    static func read(from defaults: UserDefaults) -> Self {
        defaults.string(forKey: key).flatMap(Self.init(rawValue:)) ?? .todayTotal
    }

    func save(to defaults: UserDefaults) { defaults.set(rawValue, forKey: Self.key) }
}
