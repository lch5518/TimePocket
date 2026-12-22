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
    /// Elapsed wall time for people, additive project time for attribution.
    let seconds: TimeInterval
    private(set) var projectSeconds: TimeInterval = 0
    private(set) var byProject: [UUID?: TimeInterval] = [:]
    private(set) var count: Int = 0

    init(_ sessions: [Session], now: Date, range: DateInterval, adjustments: [TimeAdjustment] = []) {
        var sessionProjectSeconds: TimeInterval = 0
        for session in sessions {
            let n = session.seconds(at: now, in: range)
            guard n > 0 else { continue }
            sessionProjectSeconds += n
            byProject[session.project, default: 0] += n
            count += 1
        }
        let coverageSeconds = byProject.count < 2 ? sessionProjectSeconds :
            Self.coverage(sessions, now: now, range: range).reduce(0) { $0 + $1.duration }
        var adjustmentNet: TimeInterval = 0
        for adjustment in adjustments where adjustment.date >= range.start && adjustment.date < range.end {
            byProject[adjustment.project, default: 0] += adjustment.seconds
            adjustmentNet += adjustment.seconds
        }
        byProject = byProject.filter { $0.value > 0 }
        projectSeconds = byProject.values.reduce(0, +)
        seconds = min(projectSeconds, max(0, coverageSeconds + adjustmentNet))
    }

    /// Clip first, then merge across projects. Paused gaps stay uncovered.
    static func coverage(_ sessions: [Session], now: Date, range: DateInterval) -> [DateInterval] {
        var spans: [DateInterval] = []
        for session in sessions {
            for span in session.spans {
                let start = max(range.start, span.start)
                let end = min(range.end, span.end ?? now)
                if start < end { spans.append(DateInterval(start: start, end: end)) }
            }
        }
        spans.sort { $0.start < $1.start }
        var merged: [DateInterval] = []
        for span in spans {
            if let last = merged.last, span.start <= last.end {
                if span.end > last.end { merged[merged.count - 1].end = span.end }
            } else {
                merged.append(span)
            }
        }
        return merged
    }
}
