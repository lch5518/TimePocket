import Foundation

/// A nil project is a real category, distinct from the unfiltered dashboard.
enum HistoryScope: Hashable {
    case all
    case project(UUID?)

    func includes(_ id: UUID?) -> Bool {
        switch self {
        case .all: return true
        case .project(let selected): return id == selected
        }
    }
}

struct FocusDay: Identifiable, Equatable {
    let date: Date
    var seconds: TimeInterval = 0
    var id: Date { date }
}

/// Values for one project selection and calendar period. The two rolling charts
/// stay anchored to today so picking a cell never moves it under the pointer.
struct FocusHistory {
    static let weekCount = 26
    static let trendDays = 28
    let range: DateInterval
    let rows: [Session]
    let adjustmentRows: [TimeAdjustment]
    let totals: Totals
    let allProjects: Totals
    let previous: TimeInterval?
    let previousPace: TimeInterval?
    let isPartialPeriod: Bool
    let hasPriorHistory: Bool
    let lifetime: TimeInterval
    let days: [FocusDay]

    var average: TimeInterval {
        totals.count == 0 ? 0 : totals.trackedSeconds / Double(totals.count)
    }

    init(sessions: [Session], adjustments: [TimeAdjustment] = [], scope: HistoryScope, period: Period, anchor: Date,
         now: Date, focusTime: Date, calendar: Calendar = .current) {
        let interval = period.range(anchor, calendar: calendar)
        range = interval
        let selected = sessions.filter { scope.includes($0.project) }
        let selectedAdjustments = adjustments.filter { scope.includes($0.project) }
        let relevant = selected.filter { session in
            session.spans.contains { span in
                let end = span.end ?? focusTime
                // Zero-duration entries must still be available to edit or delete.
                return span.start < interval.end && (end > interval.start || span.start >= interval.start)
            }
        }
        rows = relevant.sorted { $0.spans[0].start > $1.spans[0].start }
        let relevantAdjustments = selectedAdjustments.filter { $0.date >= interval.start && $0.date < interval.end }
        adjustmentRows = relevantAdjustments.sorted {
            if $0.date != $1.date { return $0.date > $1.date }
            return $0.createdAt > $1.createdAt
        }
        let summary = Totals(relevant, now: focusTime, range: interval, adjustments: relevantAdjustments, calendar: calendar)
        totals = summary
        allProjects = scope == .all ? summary : Totals(sessions, now: focusTime, range: interval, adjustments: adjustments, calendar: calendar)
        lifetime = Totals(selected, now: focusTime, range: Period.all.range(now), adjustments: selectedAdjustments, calendar: calendar).seconds
        let partial = period != .all && now >= interval.start && now < interval.end
        isPartialPeriod = partial
        hasPriorHistory = selected.contains { ($0.spans.first?.start ?? .distantFuture) < interval.start }
            || selectedAdjustments.contains { $0.date < interval.start }
        if period == .all {
            previous = nil
            previousPace = nil
        } else {
            let prior = period.range(interval.start.addingTimeInterval(-1), calendar: calendar)
            let fullPrevious = Totals(selected, now: focusTime, range: prior, adjustments: selectedAdjustments, calendar: calendar).seconds
            previous = fullPrevious
            if partial {
                let shifted = calendar.date(byAdding: period.unit, value: -1, to: now) ?? prior.end
                let priorCutoff = min(prior.end, max(prior.start, shifted))
                let paceRange = DateInterval(start: prior.start, end: priorCutoff)
                previousPace = Totals(selected, now: focusTime, range: paceRange, adjustments: selectedAdjustments, calendar: calendar).seconds
            } else {
                previousPace = fullPrevious
            }
        }

        let monday = Period.week.range(now, calendar: calendar).start
        let rawStart = calendar.date(byAdding: .day, value: -(Self.weekCount - 1) * 7, to: monday)!
        let start = calendar.dateInterval(of: .day, for: rawStart)!.start
        let today = calendar.dateInterval(of: .day, for: now)!.start
        var dates = [FocusDay]()
        var cursor = start
        while cursor <= today {
            dates.append(FocusDay(date: cursor))
            cursor = calendar.dateInterval(of: .day, for: cursor)!.end
        }
        // Split only the spans that intersect the chart. Calendar boundaries
        // account for midnight, DST and days shorter or longer than 24 hours.
        var bins = [Date: TimeInterval]()
        let window = DateInterval(start: start, end: now)
        for span in Totals.coverage(selected, now: focusTime, range: window) {
            var left = span.start
            while left < span.end {
                let day = calendar.dateInterval(of: .day, for: left)!
                let right = min(span.end, day.end)
                bins[day.start, default: 0] += right.timeIntervalSince(left)
                left = right
            }
        }
        let chartEnd = calendar.dateInterval(of: .day, for: now)!.end
        var adjustmentDays: [Date: [UUID?: TimeInterval]] = [:]
        for adjustment in selectedAdjustments where adjustment.date >= start && adjustment.date < chartEnd {
            let dayStart = calendar.startOfDay(for: adjustment.date)
            adjustmentDays[dayStart, default: [:]][adjustment.project, default: 0] += adjustment.seconds
        }
        if !adjustmentDays.isEmpty {
            let grouped = Dictionary(grouping: selected, by: \.project)
            for (dayStart, deltas) in adjustmentDays {
                let day = calendar.dateInterval(of: .day, for: dayStart)!
                let result = Totals.adjustDay(sessionsByProject: grouped, now: focusTime, day: day, deltas: deltas)
                bins[day.start] = result.adjustedWall
            }
        }
        for index in dates.indices {
            dates[index].seconds = max(0, bins[dates[index].date] ?? 0)
        }
        days = dates
    }
}
