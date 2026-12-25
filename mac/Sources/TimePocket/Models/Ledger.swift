import Foundation
import SwiftUI

struct Problem: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct Project: Codable, Identifiable, Equatable {
    static let maxWeeklyGoalMinutes = 7 * 24 * 60

    enum WeeklyGoalParseResult: Equatable {
        case empty
        case valid(Int)
        case invalid
        case exceedsLimit
    }

    var id = UUID()
    var name: String
    var archived = false
    var color: ProjectColor?
    var weeklyGoalMinutes: Int? = nil

    var weeklyGoalSeconds: TimeInterval? {
        weeklyGoalMinutes.map { TimeInterval($0) * 60 }
    }

    static func parseWeeklyGoal(hoursText: String, minutesText: String) -> WeeklyGoalParseResult {
        let trimmedHours = hoursText.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedMinutes = minutesText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedHours.isEmpty && trimmedMinutes.isEmpty { return .empty }
        let hours: Int
        if trimmedHours.isEmpty {
            hours = 0
        } else if let parsed = Int(trimmedHours), parsed >= 0 {
            hours = parsed
        } else {
            return .invalid
        }
        let minutes: Int
        if trimmedMinutes.isEmpty {
            minutes = 0
        } else if let parsed = Int(trimmedMinutes), parsed >= 0 {
            minutes = parsed
        } else {
            return .invalid
        }
        let (hourMinutes, mulOverflow) = hours.multipliedReportingOverflow(by: 60)
        if mulOverflow { return .exceedsLimit }
        let (total, addOverflow) = hourMinutes.addingReportingOverflow(minutes)
        if addOverflow { return .exceedsLimit }
        if total == 0 { return .empty }
        if total > maxWeeklyGoalMinutes { return .exceedsLimit }
        return .valid(total)
    }
}

struct WeeklyTargetProgress: Equatable {
    let trackedSeconds: TimeInterval
    let goalMinutes: Int

    var goalSeconds: TimeInterval { TimeInterval(goalMinutes) * 60 }
    var ratio: Double { goalSeconds > 0 ? max(0, trackedSeconds / goalSeconds) : 0 }
    var clampedRatio: Double { min(1, ratio) }
    var percent: Int { Int((ratio * 100).rounded()) }
}

struct Span: Codable, Equatable, Identifiable {
    var id = UUID()
    var start: Date
    var end: Date?
    func seconds(at now: Date, in range: DateInterval? = nil) -> TimeInterval {
        let left = max(start, range?.start ?? start)
        let right = min(end ?? now, range?.end ?? .distantFuture)
        return max(0, right.timeIntervalSince(left))
    }
}

enum Pause: String, Codable {
    case manual, sleep, quit
    var label: String {
        switch self {
        case .manual: return L10n.paused
        case .sleep: return L10n.sleepPause
        case .quit: return L10n.quitPause
        }
    }
}

struct Session: Codable, Equatable, Identifiable {
    var id = UUID()
    var project: UUID?
    var spans: [Span]
    var note = ""
    var pause: Pause?
    var running: Bool { spans.last?.end == nil }
    func seconds(at now: Date, in range: DateInterval? = nil) -> TimeInterval {
        spans.reduce(0) { $0 + $1.seconds(at: now, in: range) }
    }
    mutating func close(at date: Date) throws {
        guard let last = spans.last, date >= (last.end ?? last.start) else {
            throw Problem(L10n.clockChanged)
        }
        if running { spans[spans.count-1].end = date }
    }
}

struct SwitchUndo {
    let before: Session
    let afterID: UUID
    let date: Date
    let finishedCount: Int
    let finishedSessionIDs: [UUID]
    let previousLedger: Ledger?

    init(
        before: Session,
        afterID: UUID,
        date: Date,
        finishedCount: Int = 1,
        finishedSessionIDs: [UUID]? = nil,
        previousLedger: Ledger? = nil
    ) {
        self.before = before
        self.afterID = afterID
        self.date = date
        self.finishedCount = finishedCount
        self.finishedSessionIDs = finishedSessionIDs ?? [before.id]
        self.previousLedger = previousLedger
    }
}

struct Shortcut: Codable, Equatable, Hashable {
    var code: UInt32
    var flags: UInt32
    var label: String
}

struct Ledger: Codable, Equatable {
    // Legacy reserved value is part of the existing file format, independent of UI language.
    private static let legacyUnassignedName = "미분류"
    var version = 1
    var projects: [Project] = []
    var history: [Session] = []
    var current: Session?
    var additional: [ProjectTimer]?
    var parallelEnabled: Bool?
    var lastSeen: Date?
    var pomodoro: Pomodoro?
    var showName = false
    var shortcuts: [String: Shortcut] = [:]
    var timeAdjustments: [TimeAdjustment]?

    var adjustments: [TimeAdjustment] { timeAdjustments ?? [] }
    var visible: [Project] { projects.filter { !$0.archived } }
    var sessions: [Session] { history + activeSessions }
    func name(_ id: UUID?) -> String { projects.first { $0.id == id }?.name ?? L10n.unassigned }
    func projectColor(for id: UUID?) -> ProjectColor? {
        guard let id, let index = projects.firstIndex(where: { $0.id == id }) else { return nil }
        if let color = projects[index].color { return color }
        let palette = ProjectColor.allCases
        return palette[index % palette.count]
    }
    func tintColor(for id: UUID?) -> Color { projectColor(for: id)?.color ?? .secondary }
    func total(at date: Date, in range: DateInterval, calendar: Calendar = .current) -> TimeInterval {
        Totals(sessions, now: date, range: range, adjustments: adjustments, calendar: calendar).seconds
    }
    func projectDayTotal(_ project: UUID?, on date: Date, at now: Date, calendar: Calendar = .current) -> TimeInterval {
        let range = Period.day.range(date, calendar: calendar)
        return Totals(sessions, now: now, range: range, adjustments: adjustments, calendar: calendar).byProject[project] ?? 0
    }
    func previewProjectDayTotal(_ project: UUID?, on date: Date, adding delta: TimeInterval, at now: Date, calendar: Calendar = .current) -> TimeInterval {
        let range = Period.day.range(date, calendar: calendar)
        let extra = TimeAdjustment(project: project, date: date, seconds: delta, createdAt: now)
        return Totals(sessions, now: now, range: range, adjustments: adjustments + [extra], calendar: calendar).byProject[project] ?? 0
    }

    static func normalizeWeeklyGoal(_ minutes: Int?) throws -> Int? {
        guard let minutes, minutes != 0 else { return nil }
        guard (1...Project.maxWeeklyGoalMinutes).contains(minutes) else {
            throw Problem(L10n.invalidWeeklyGoal)
        }
        return minutes
    }

    @discardableResult
    mutating func saveProject(_ name: String, id: UUID? = nil, color: ProjectColor? = nil, weeklyGoalMinutes: Int?? = nil) throws -> UUID {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        guard (1...80).contains(clean.count), clean != Self.legacyUnassignedName,
              clean.rangeOfCharacter(from: .controlCharacters) == nil else {
            throw Problem(L10n.invalidName)
        }
        if let other = projects.first(where: { $0.id != id && $0.name.caseInsensitiveCompare(clean) == .orderedSame }) {
            throw Problem(other.archived ? L10n.alreadyArchived : L10n.duplicateName)
        }
        let normalizedGoal: Int??
        if let weeklyGoalMinutes {
            normalizedGoal = .some(try Self.normalizeWeeklyGoal(weeklyGoalMinutes))
        } else {
            normalizedGoal = nil
        }
        if let id {
            guard let i = projects.firstIndex(where: { $0.id == id }) else { throw Problem(L10n.missingProject) }
            projects[i].name = clean
            if let color { projects[i].color = color }
            if let goal = normalizedGoal { projects[i].weeklyGoalMinutes = goal }
            return id
        }
        let p = Project(name: clean, color: color ?? ProjectColor.nextAuto(for: visible), weeklyGoalMinutes: normalizedGoal ?? nil)
        projects.append(p)
        return p.id
    }

    mutating func setWeeklyGoal(_ minutes: Int?, for id: UUID) throws {
        guard let i = projects.firstIndex(where: { $0.id == id }) else { throw Problem(L10n.missingProject) }
        projects[i].weeklyGoalMinutes = try Self.normalizeWeeklyGoal(minutes)
    }

    mutating func setProjectColor(_ color: ProjectColor, for id: UUID) {
        guard let i = projects.firstIndex(where: { $0.id == id }) else { return }
        projects[i].color = color
    }

    /// Materializes deterministic colors for pre-1.3 projects so reordering or archiving never shifts them.
    mutating func fixProjectColors() {
        guard projects.contains(where: { $0.color == nil }) else { return }
        let resolved = projects.map { projectColor(for: $0.id) }
        for index in projects.indices where projects[index].color == nil {
            projects[index].color = resolved[index]
        }
    }

    mutating func archive(_ id: UUID) throws {
        guard let i = projects.firstIndex(where: { $0.id == id }) else { return }
        guard timer(for: id) == nil else { throw Problem(L10n.finishProject) }
        var p = projects.remove(at: i)
        p.archived.toggle()
        shortcuts.removeValue(forKey: id.uuidString)
        projects.append(p)
    }

    mutating func reorder(_ indices: IndexSet, to offset: Int) {
        var items = visible
        guard (0...items.count).contains(offset), indices.allSatisfy(items.indices.contains) else { return }
        let moving = indices.map { items[$0] }
        for i in indices.reversed() { items.remove(at: i) }
        items.insert(contentsOf: moving, at: offset - indices.filter { $0 < offset }.count)
        projects = items + projects.filter(\.archived)
    }

    @discardableResult
    mutating func select(_ id: UUID?, at date: Date) throws -> SwitchUndo? {
        guard id == nil || visible.contains(where: { $0.id == id }) else { throw Problem(L10n.unavailable) }
        guard additional == nil else { throw Problem(L10n.finishFirst) }
        let sameProject = current != nil && current?.project == id
        if try completeIfDue(at: date), sameProject { return nil }
        if plan.rest != nil { plan.rest = nil }
        if var old = current, old.project == id {
            if !old.running {
                try old.close(at: date)
                old.pause = nil
                old.spans.append(Span(start: date))
                current = old
                lastSeen = date
            }
            return nil
        }
        let before = current
        if before != nil { try closeSession(at: date) }
        let next = Session(project: id, spans: [Span(start: date)])
        current = next
        lastSeen = date
        return before.map { SwitchUndo(before: $0, afterID: next.id, date: date) }
    }

    mutating func undo(_ item: SwitchUndo, at date: Date) throws {
        guard (0..<10).contains(date.timeIntervalSince(item.date)) else {
            throw Problem(L10n.undoExpired)
        }
        if let previous = item.previousLedger {
            guard current?.id == item.afterID,
                  current?.running == true,
                  timers.count == 1,
                  history.count >= item.finishedSessionIDs.count,
                  Array(history.suffix(item.finishedSessionIDs.count).map(\.id)) == item.finishedSessionIDs else {
                throw Problem(L10n.undoExpired)
            }
            history = previous.history
            current = previous.current
            additional = previous.additional
            pomodoro = previous.pomodoro
            version = max(version, previous.version)
            lastSeen = previous.current?.running == true ? date : nil
            try completeIfDue(at: date)
            try validate()
            return
        }
        guard current?.id == item.afterID, current?.running == true,
              history.last?.id == item.before.id else {
            throw Problem(L10n.undoExpired)
        }
        history.removeLast()
        current = item.before
        lastSeen = item.before.running ? date : nil
        try completeIfDue(at: date)
    }

    mutating func pause(_ reason: Pause, at date: Date) throws {
        guard let session = current, session.running else { return }
        if reason == .manual { try toggleTimer(session.project, at: date) }
        else { try suspendAll(reason, at: date) }
    }

    mutating func finish(at date: Date) throws {
        guard let timer = timers.first else { return }
        try finishTimer(timer.project, at: date)
    }

    mutating func closeSession(at date: Date) throws {
        guard var s = current else { return }
        try s.close(at: date)
        s.pause = nil
        history.append(s)
        current = nil
        lastSeen = nil
        if pomodoro?.extraSeconds != nil {
            pomodoro?.extraSeconds = nil
        }
    }

    @discardableResult
    mutating func addCompletedSession(project: UUID?, start: Date, end: Date, note: String, now: Date = Date()) throws -> Session {
        guard project == nil || projects.contains(where: { $0.id == project }) else {
            throw Problem(L10n.missingProject)
        }
        guard start >= Date(timeIntervalSince1970: 0) else {
            throw Problem(L10n.checkTimes)
        }
        guard end > start, end <= now else {
            throw Problem(L10n.invalidEnd)
        }
        let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let session = Session(project: project, spans: [Span(start: start, end: end)], note: cleanNote)
        var candidate = self
        let interval = DateInterval(start: start, end: end)
        if candidate.version == 1, candidate.parallelEnabled != false,
           candidate.sessions.contains(where: { other in
               other.project != project && other.seconds(at: now, in: interval) > 0
           }) {
            candidate.version = 2
        }
        candidate.history.append(session)
        try candidate.validate(now: now)
        self = candidate
        return session
    }

    mutating func addAdjustment(_ adjustment: TimeAdjustment, now: Date = Date(), calendar: Calendar = .current) throws {
        guard adjustment.project == nil || projects.contains(where: { $0.id == adjustment.project }) else {
            throw Problem(L10n.missingProject)
        }
        guard !adjustments.contains(where: { $0.id == adjustment.id }) else {
            throw Problem(L10n.invalidFile)
        }
        guard adjustment.seconds.isFinite, adjustment.seconds != 0, abs(adjustment.seconds) <= TimeAdjustment.maxDuration else {
            throw Problem(L10n.invalidAdjustmentDuration)
        }
        guard adjustment.date >= Date(timeIntervalSince1970: 0), adjustment.date <= now else {
            throw Problem(L10n.invalidAdjustmentDate)
        }
        let currentTotal = projectDayTotal(adjustment.project, on: adjustment.date, at: now, calendar: calendar)
        if adjustment.seconds < 0 {
            guard currentTotal + adjustment.seconds >= 0 else {
                throw Problem(L10n.subtractExceedsTotal)
            }
        } else {
            let dayLength = calendar.dateInterval(of: .day, for: adjustment.date)?.duration ?? TimeAdjustment.maxDuration
            guard currentTotal + adjustment.seconds <= dayLength else {
                throw Problem(L10n.addExceedsDayLength)
            }
        }
        var items = adjustments
        items.append(adjustment)
        timeAdjustments = items
    }

    mutating func deleteAdjustment(_ id: UUID) {
        guard var items = timeAdjustments else { return }
        items.removeAll { $0.id == id }
        timeAdjustments = items.isEmpty ? nil : items
    }

    static func coveredDays(of session: Session, at now: Date, calendar: Calendar = .current) -> Set<Date> {
        var days = Set<Date>()
        for span in session.spans {
            var left = calendar.startOfDay(for: span.start)
            let end = max(span.start, span.end ?? now)
            let endDay = calendar.startOfDay(for: end)
            days.insert(left)
            while left < endDay {
                guard let next = calendar.date(byAdding: .day, value: 1, to: left) else { break }
                left = calendar.startOfDay(for: next)
                days.insert(left)
            }
        }
        return days
    }

    @discardableResult
    mutating func trimOrphanedSubtractions(
        for projects: Set<UUID?>,
        on days: Set<Date>,
        at now: Date,
        calendar: Calendar = .current
    ) -> Int {
        guard var items = timeAdjustments, !items.isEmpty else { return 0 }
        var affected = 0
        for dayStart in days {
            guard let dayRange = calendar.dateInterval(of: .day, for: dayStart) else { continue }
            for project in projects {
                let matchingIndices = items.indices.filter { index in
                    items[index].project == project &&
                    items[index].seconds < 0 &&
                    calendar.startOfDay(for: items[index].date) == dayStart
                }
                guard !matchingIndices.isEmpty else { continue }
                let tracked = sessions
                    .filter { $0.project == project }
                    .reduce(0.0) { $0 + $1.seconds(at: now, in: dayRange) }
                let positive = items
                    .filter { $0.project == project && $0.seconds > 0 && calendar.startOfDay(for: $0.date) == dayStart }
                    .reduce(0.0) { $0 + $1.seconds }
                let available = tracked + positive
                let subtracted = matchingIndices.reduce(0.0) { $0 + abs(items[$1].seconds) }
                guard subtracted > available + 0.0001 else { continue }

                var excess = subtracted - available
                let ordered = matchingIndices.sorted { a, b in
                    if items[a].createdAt != items[b].createdAt { return items[a].createdAt > items[b].createdAt }
                    return a > b
                }
                var toRemove = Set<Int>()
                for index in ordered where excess > 0.0001 {
                    let amount = abs(items[index].seconds)
                    if amount <= excess + 0.0001 {
                        toRemove.insert(index)
                        excess = max(0, excess - amount)
                        affected += 1
                    } else {
                        items[index].seconds = -(amount - excess)
                        excess = 0
                        affected += 1
                    }
                }
                if !toRemove.isEmpty {
                    for index in toRemove.sorted(by: >) { items.remove(at: index) }
                }
            }
        }
        timeAdjustments = items.isEmpty ? nil : items
        return affected
    }

    func orphanedSubtractionCount(deleting session: Session, at now: Date, calendar: Calendar = .current) -> Int {
        var copy = self
        copy.history.removeAll { $0.id == session.id }
        let days = Self.coveredDays(of: session, at: now, calendar: calendar)
        return copy.trimOrphanedSubtractions(for: [session.project], on: days, at: now, calendar: calendar)
    }

    func orphanedSubtractionCount(replacing original: Session, with draft: Session, at now: Date, calendar: Calendar = .current) -> Int {
        guard let index = history.firstIndex(where: { $0.id == original.id }) else { return 0 }
        var copy = self
        copy.history[index] = draft
        let days = Self.coveredDays(of: original, at: now, calendar: calendar)
            .union(Self.coveredDays(of: draft, at: now, calendar: calendar))
        return copy.trimOrphanedSubtractions(for: [original.project, draft.project], on: days, at: now, calendar: calendar)
    }

    /// Produces a quiescent copy containing all projects, completed history, adjustments,
    /// shortcuts and settings, with active timers/breaks stripped so backups succeed anytime.
    func completedSnapshot() -> Ledger {
        var snapshot = self
        snapshot.current = nil
        snapshot.additional = nil
        snapshot.lastSeen = nil
        if var plan = snapshot.pomodoro {
            plan.rest = nil
            plan.completed = 0
            snapshot.pomodoro = plan
        }
        if !(1...2).contains(snapshot.version) {
            snapshot.version = 2
        }
        return snapshot
    }

    func validate(backup: Bool = false, now: Date = Date()) throws {
        guard (1...2).contains(version), !backup || !timerInUse else { throw Problem(L10n.invalidBackup) }
        try pomodoro?.validate(in: self)
        let pids = Set(projects.map(\.id))
        let invalid = Problem(L10n.invalidFile)
        let activeIDs = Set(activeSessions.map(\.id))
        guard pids.count == projects.count, Set(sessions.map(\.id)).count == sessions.count,
              additional == nil || (version == 2 && timerInUse && parallelEnabled != false),
              Set(timers.map(\.project)).count == timers.count,
              runningCount == 0 || current?.running == true,
              current?.project == nil || visible.contains(where: { $0.id == current?.project }),
              history.allSatisfy({ $0.pause == nil }),
              (current?.running == true) == (lastSeen != nil) else { throw invalid }
        for timer in timers {
            guard (timer.session != nil) != (timer.rest != nil),
                  timer.project == nil || visible.contains(where: { $0.id == timer.project }),
                  (0..<plan.rounds).contains(timer.completed),
                  plan.enabled || (timer.completed == 0 && timer.rest == nil),
                  timer.rest.map({ $0.isLong == (timer.completed == 0) }) ?? true else { throw invalid }
            if let extra = timer.extraSeconds {
                guard extra.isFinite, extra > 0, plan.enabled, timer.session != nil else { throw invalid }
            }
        }
        var check = Ledger()
        for p in projects {
            guard p.name == p.name.trimmingCharacters(in: .whitespacesAndNewlines) else { throw invalid }
            if let goal = p.weeklyGoalMinutes {
                guard (1...Project.maxWeeklyGoalMinutes).contains(goal) else { throw invalid }
            }
            try check.saveProject(p.name)
        }
        let allowed = Set(visible.map { $0.id.uuidString } + ["panel","pause","end"])
        var pairs = Set<[UInt32]>()
        for (key, value) in shortcuts {
            guard allowed.contains(key), value.flags & 0x1900 != 0, value.flags & ~UInt32(0x1B00) == 0,
                  value.code < 128, !value.label.isEmpty, value.label.count <= 32,
                  pairs.insert([value.code,value.flags]).inserted else { throw invalid }
        }
        var periods: [(Span,UUID?)] = []
        var ids = Set<UUID>()
        for s in sessions {
            guard !s.spans.isEmpty, s.project.map(pids.contains) ?? true else { throw invalid }
            var prior: Date?
            for (i,span) in s.spans.enumerated() {
                guard ids.insert(span.id).inserted, span.start >= (prior ?? .distantPast),
                      span.start >= Date(timeIntervalSince1970: 0) else { throw invalid }
                if let end = span.end {
                    guard end >= span.start, !backup || end <= now else { throw Problem(L10n.checkTimes) }
                } else {
                    guard activeIDs.contains(s.id), i == s.spans.count-1, s.pause == nil,
                          let seen = lastSeen, seen >= span.start else { throw invalid }
                }
                if span.end != span.start { periods.append((span, s.project)) }
                prior = span.end
            }
            if activeIDs.contains(s.id) && !s.running && s.pause == nil { throw invalid }
        }
        periods.sort { $0.0.start < $1.0.start }
        var latest: [UUID?: (Span, UUID?)] = [:]
        for (span, project) in periods {
            // Version 1 never allowed concurrent work. Version 2 permits it
            // between different projects only, including the unassigned bucket.
            let key = version == 1 ? nil : project
            if let prior = latest[key], (prior.0.end ?? .distantFuture) > span.start {
                throw Problem(L10n.overlap(name(prior.1), name(project), span.start))
            }
            latest[key] = (span, project)
        }
        if let timeAdjustments {
            try TimeAdjustment.validate(timeAdjustments, projectIDs: pids, backup: backup, now: now)
        }
    }
}

/// Geometry is in points relative to the full scrollable stack.
enum RowDrop {
    static func target(_ point: CGPoint, count: Int) -> Int? {
        guard (0..<316).contains(point.x), point.y >= 0, point.y < 40 * CGFloat(count) else { return nil }
        return Int(point.y / 40)
    }

    static func offset(from index: Int, to point: CGPoint, count: Int) -> Int? {
        guard let i = target(point,count:count), index != i else { return nil }
        return i > index ? i+1 : i
    }
}
