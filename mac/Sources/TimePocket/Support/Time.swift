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
    private(set) var trackedSeconds: TimeInterval = 0
    private(set) var projectSeconds: TimeInterval = 0
    private(set) var byProject: [UUID?: TimeInterval] = [:]
    private(set) var count: Int = 0

    struct DayAdjustment {
        let projectChanges: [UUID?: TimeInterval]
        let wallDelta: TimeInterval
        let adjustedWall: TimeInterval
    }

    init(_ sessions: [Session], now: Date, range: DateInterval, adjustments: [TimeAdjustment] = [], calendar: Calendar = .current) {
        var sessionProjectSeconds: TimeInterval = 0
        for session in sessions {
            let n = session.seconds(at: now, in: range)
            guard n > 0 else { continue }
            sessionProjectSeconds += n
            byProject[session.project, default: 0] += n
            count += 1
        }
        trackedSeconds = sessionProjectSeconds
        var wall = byProject.count < 2 ? sessionProjectSeconds :
            Self.coverage(sessions, now: now, range: range).reduce(0) { $0 + $1.duration }

        var days: [Date: [UUID?: TimeInterval]] = [:]
        for adjustment in adjustments where adjustment.date >= range.start && adjustment.date < range.end {
            days[calendar.startOfDay(for: adjustment.date), default: [:]][adjustment.project, default: 0] += adjustment.seconds
        }
        if !days.isEmpty {
            let grouped = Dictionary(grouping: sessions, by: \.project)
            for (start, deltas) in days {
                let rawDay = calendar.dateInterval(of: .day, for: start)!
                let clampedStart = max(rawDay.start, range.start)
                let clampedEnd = min(rawDay.end, range.end)
                guard clampedStart < clampedEnd else { continue }
                let clipped = DateInterval(start: clampedStart, end: clampedEnd)
                let result = Self.adjustDay(sessionsByProject: grouped, now: now, day: clipped, deltas: deltas)
                for (project, change) in result.projectChanges {
                    byProject[project, default: 0] += change
                }
                wall += result.wallDelta
            }
        }
        byProject = byProject.filter { $0.value > 0 }
        projectSeconds = byProject.values.reduce(0, +)
        seconds = min(projectSeconds, max(0, wall))
    }

    /// Trims subtracted time from a project's exclusive spans first, then shared spans,
    /// in deterministic project-ID order so one project's subtraction never removes another's time.
    static func adjustDay(
        sessionsByProject: [UUID?: [Session]],
        now: Date,
        day: DateInterval,
        deltas: [UUID?: TimeInterval]
    ) -> DayAdjustment {
        var spans: [UUID?: [DateInterval]] = [:]
        for (project, rows) in sessionsByProject {
            let covered = Self.coverage(rows, now: now, range: day)
            if !covered.isEmpty { spans[project] = covered }
        }
        let before = Self.length(Self.union(spans.values.flatMap { $0 }))
        var added: TimeInterval = 0
        var changes: [UUID?: TimeInterval] = [:]
        for (project, net) in deltas.sorted(by: { ($0.key?.uuidString ?? "") < ($1.key?.uuidString ?? "") }) {
            let tracked = Self.length(spans[project] ?? [])
            let change = max(0, tracked + net) - tracked
            if change != 0 { changes[project] = change }
            if change > 0 {
                added += change
                continue
            }
            guard change < 0, let own = spans[project] else { continue }
            let others = Self.union(spans.filter { $0.key != project }.values.flatMap { $0 })
            let alone = Self.subtract(own, others)
            let shared = Self.subtract(own, alone)
            let first = Self.drop(alone, -change)
            let remaining = Self.union(first.rest + Self.drop(shared, first.left).rest)
            if remaining.isEmpty {
                spans.removeValue(forKey: project)
            } else {
                spans[project] = remaining
            }
        }
        let after = Self.length(Self.union(spans.values.flatMap { $0 })) + added
        return DayAdjustment(projectChanges: changes, wallDelta: after - before, adjustedWall: after)
    }

    static func length(_ intervals: [DateInterval]) -> TimeInterval {
        intervals.reduce(0) { $0 + $1.duration }
    }

    static func union(_ intervals: [DateInterval]) -> [DateInterval] {
        var merged: [DateInterval] = []
        for span in intervals.sorted(by: { $0.start < $1.start }) {
            if let last = merged.last, span.start <= last.end {
                if span.end > last.end { merged[merged.count - 1].end = span.end }
            } else {
                merged.append(span)
            }
        }
        return merged
    }

    static func subtract(_ intervals: [DateInterval], _ cut: [DateInterval]) -> [DateInterval] {
        var output: [DateInterval] = []
        for span in intervals {
            var left = span.start
            for hole in cut where hole.end > left && hole.start < span.end {
                if hole.start > left { output.append(DateInterval(start: left, end: hole.start)) }
                left = max(left, hole.end)
            }
            if left < span.end { output.append(DateInterval(start: left, end: span.end)) }
        }
        return output
    }

    static func drop(_ intervals: [DateInterval], _ amount: TimeInterval) -> (rest: [DateInterval], left: TimeInterval) {
        var remaining = amount
        var output: [DateInterval] = []
        for span in intervals {
            if remaining >= span.duration {
                remaining -= span.duration
            } else {
                output.append(DateInterval(start: span.start.addingTimeInterval(remaining), end: span.end))
                remaining = 0
            }
        }
        return (output, remaining)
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
