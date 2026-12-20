import Foundation

enum Period: String, CaseIterable, Identifiable {
    case day, week, month, all
    var label: String {
        switch self {
        case .day: return L10n.day
        case .week: return L10n.week
        case .month: return L10n.month
        case .all: return L10n.all
        }
    }
    var id: Self { self }
    var unit: Calendar.Component {
        switch self { case .week: return .weekOfYear; case .month: return .month; default: return .day }
    }
    func range(_ anchor: Date, calendar: Calendar = .current) -> DateInterval {
        if self == .all { return DateInterval(start: .distantPast, end: .distantFuture) }
        var c = calendar
        c.firstWeekday = 2
        return c.dateInterval(of: unit, for: anchor)!
    }
    func title(_ date: Date, language: AppLanguage = .current) -> String {
        switch self {
        case .all: return language.choose("All Sessions", "전체 기록")
        case .day: return date.formatted(.dateTime.year().month().day().weekday().locale(language.locale))
        case .month: return date.formatted(.dateTime.year().month().locale(language.locale))
        case .week:
            let interval = range(date)
            return interval.start.formatted(.dateTime.year().month().day().locale(language.locale)) + " – " + interval.end.addingTimeInterval(-1).formatted(.dateTime.month().day().locale(language.locale))
        }
    }
}
enum Clock {
    static func countdown(_ remaining: TimeInterval) -> String {
        let n = max(0, ceil(remaining))
        let text = full(n)
        return n < 3600 ? String(text.dropFirst(3)) : text
    }

    static func full(_ value: TimeInterval) -> String {
        let n = max(0,Int(value))
        return String(format: "%02ld:%02ld:%02ld", n / 3600, n / 60 % 60, n % 60)
    }
    static func brief(_ value: TimeInterval, language: AppLanguage = .current) -> String {
        language.duration(Int(value))
    }
}
struct Totals {
    var seconds: TimeInterval = 0
    var byProject: [UUID?: TimeInterval] = [:]
    var count: Int = 0
    init(_ sessions: [Session], now: Date, range: DateInterval) {
        for session in sessions {
            let n = session.seconds(at: now, in: range)
            guard n > 0 else { continue }
            seconds += n
            byProject[session.project, default:0] += n
            count += 1
        }
    }
}
