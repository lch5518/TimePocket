import Foundation

/// Each project has its own session or Pomodoro break. Duration and sound
/// preferences are shared, while progress belongs to the project.
struct ProjectTimer: Codable, Equatable, Identifiable {
    var session: Session?
    var rest: Pomodoro.Rest?
    var completed: Int = 0
    var extraSeconds: TimeInterval?
    var project: UUID? { session?.project ?? rest?.project }
    var id: UUID? { project }
    var running: Bool { session?.running == true }

    func targetDuration(plan: Pomodoro) -> TimeInterval {
        plan.duration + max(0, extraSeconds ?? 0)
    }

    func deadline(plan: Pomodoro) -> Date? {
        guard plan.enabled, let session, session.running, let start = session.spans.last?.start else { return nil }
        return start.addingTimeInterval(max(0, targetDuration(plan: plan) - session.seconds(at: start)))
    }

    func elapsed(at date: Date, plan: Pomodoro) -> TimeInterval {
        session?.seconds(at: min(date, deadline(plan: plan) ?? .distantFuture)) ?? 0
    }

    func clock(at date: Date, plan: Pomodoro) -> String {
        if let rest { return date >= rest.end ? L10n.ready : Clock.countdown(rest.end.timeIntervalSince(date)) }
        let seconds = elapsed(at: date, plan: plan)
        return plan.enabled ? Clock.countdown(targetDuration(plan: plan) - seconds) : Clock.full(seconds)
    }
}

extension Ledger {
    // Keep the primary timer in the original SQLite fields. Version 1 files
    // have no additional timers and need no rewrite when opened.
    var timers: [ProjectTimer] {
        guard current != nil || plan.rest != nil else { return [] }
        return [ProjectTimer(session: current, rest: plan.rest, completed: plan.completed, extraSeconds: plan.extraSeconds)] + (additional ?? [])
    }
    var activeSessions: [Session] { timers.compactMap(\.session) }
    var runningCount: Int { timers.filter(\.running).count }
    var nextDeadline: Date? { timers.compactMap { $0.deadline(plan: plan) }.min() }
    func timer(for project: UUID?) -> ProjectTimer? { timers.first { $0.project == project } }

    private mutating func install(_ values: [ProjectTimer], at stamp: Date) {
        var ordered = values
        if let index = ordered.firstIndex(where: \.running), index != 0 {
            ordered.insert(ordered.remove(at: index), at: 0)
        }
        current = ordered.first?.session
        if plan.enabled {
            plan.rest = ordered.first?.rest
            plan.completed = ordered.first?.completed ?? 0
            plan.extraSeconds = ordered.first?.session != nil ? ordered.first?.extraSeconds : nil
        } else if pomodoro != nil {
            plan.extraSeconds = nil
        }
        lastSeen = current?.running == true ? stamp : nil
        additional = ordered.count > 1 ? Array(ordered.dropFirst()) : nil
        if additional != nil { version = 2 }
    }

    /// Timers resume without opening a second span for an already running project.
    mutating func startAlongside(_ project: UUID?, at date: Date) throws {
        guard project == nil || visible.contains(where: { $0.id == project }) else { throw Problem(L10n.unavailable) }
        let justFinished = try advanceTimers(at: date)
        if justFinished.contains(project) { return }
        var values = timers
        var timer = ProjectTimer()
        if let index = values.firstIndex(where: { $0.project == project }) {
            timer = values.remove(at: index)
        }
        if var session = timer.session {
            if !session.running {
                try session.close(at: date)
                session.pause = nil
                session.spans.append(Span(start: date))
                timer.session = session
            }
        } else {
            timer.rest = nil
            timer.extraSeconds = nil
            timer.session = Session(project: project, spans: [Span(start: date)])
        }
        values.insert(timer, at: 0)
        install(values, at: date)
    }

    @discardableResult
    mutating func advanceTimers(at date: Date) throws -> Set<UUID?> {
        var due = Set<UUID?>()
        var values = timers
        for i in values.indices {
            guard let end = values[i].deadline(plan: plan), date >= end,
                  var session = values[i].session else { continue }
            try session.close(at: end)
            history.append(session)
            var cycle = plan
            cycle.completed = values[i].completed
            cycle.beginRest(after: end, project: session.project)
            values[i] = ProjectTimer(rest: cycle.rest, completed: cycle.completed)
            due.insert(session.project)
        }
        if !due.isEmpty { install(values, at: date) }
        return due
    }

    mutating func toggleTimer(_ project: UUID?, at date: Date) throws {
        guard let timer = timer(for: project) else { return }
        if !timer.running {
            try startAlongside(project, at: date)
            return
        }
        if try advanceTimers(at: date).contains(project) { return }
        var values = timers
        guard let i = values.firstIndex(where: { $0.project == project }) else { return }
        try values[i].session?.close(at: date)
        values[i].session?.pause = .manual
        install(values, at: date)
    }

    mutating func finishTimer(_ project: UUID?, at date: Date) throws {
        if try advanceTimers(at: date).contains(project) { return }
        var values = timers
        guard let index = values.firstIndex(where: { $0.project == project }) else { return }
        if var session = values.remove(at: index).session {
            try session.close(at: date)
            session.pause = nil
            history.append(session)
        }
        install(values, at: date)
    }

    mutating func suspendAll(_ reason: Pause, at date: Date) throws {
        try advanceTimers(at: date)
        var values = timers
        for i in values.indices where values[i].running {
            try values[i].session?.close(at: date)
            values[i].session?.pause = reason
        }
        install(values, at: date)
    }

    mutating func resolveRunning(at date: Date) throws {
        try advanceTimers(at: date)
        for timer in timers where timer.running {
            try finishTimer(timer.project, at: date)
        }
    }

    /// Excludes an idle interval (`since ..< resumingAt`) from all currently running timers.
    mutating func trimIdleFromRunning(since idleStart: Date, resumingAt: Date, at now: Date, keepRunning: Bool) throws {
        let cut = min(idleStart, now)
        try advanceTimers(at: cut)
        var values = timers
        var changed = false
        for i in values.indices {
            guard var session = values[i].session, session.running,
                  let last = session.spans.last else { continue }
            let effectiveCut = max(last.start, cut)
            let resume = min(now, max(effectiveCut, resumingAt))
            if keepRunning {
                if effectiveCut <= last.start {
                    session.spans[session.spans.count - 1].start = resume
                } else if resume > effectiveCut {
                    try session.close(at: effectiveCut)
                    session.pause = nil
                    session.spans.append(Span(start: resume))
                }
            } else {
                try session.close(at: effectiveCut)
                session.pause = .manual
            }
            values[i].session = session
            changed = true
        }
        if changed {
            install(values, at: now)
        }
    }

    /// Excludes an idle interval (`since ..< resumingAt`) from all currently running timers
    /// and records that interval as a completed session on `targetProject`.
    mutating func moveIdleTime(
        since idleStart: Date,
        resumingAt: Date,
        to targetProject: UUID?,
        at now: Date,
        keepRunning: Bool
    ) throws {
        guard targetProject == nil || projects.contains(where: { $0.id == targetProject }) else {
            throw Problem(L10n.missingProject)
        }
        var candidate = self
        let cut = min(idleStart, now)
        let end = min(now, max(cut, resumingAt))
        try candidate.trimIdleFromRunning(since: idleStart, resumingAt: resumingAt, at: now, keepRunning: keepRunning)
        if end > cut {
            try candidate.addCompletedSession(project: targetProject, start: cut, end: end, note: "", now: now)
        } else {
            try candidate.validate(now: now)
        }
        self = candidate
    }

    /// Shifts the start of a currently running timer earlier by `secondsEarlier`.
    mutating func shiftRunningStart(for project: UUID?, by secondsEarlier: TimeInterval, at now: Date) throws {
        guard secondsEarlier.isFinite, secondsEarlier > 0 else {
            throw Problem(L10n.checkTimes)
        }
        guard let session = timer(for: project)?.session, session.running,
              let currentStart = session.spans.last?.start else {
            throw Problem(L10n.timerNotRunning)
        }
        try shiftRunningStart(for: project, to: currentStart.addingTimeInterval(-secondsEarlier), at: now)
    }

    /// Shifts the start of a currently running timer earlier to `newStart`.
    mutating func shiftRunningStart(for project: UUID?, to newStart: Date, at now: Date) throws {
        var candidate = self
        var values = candidate.timers
        guard let timerIndex = values.firstIndex(where: { $0.project == project }),
              var session = values[timerIndex].session, session.running,
              let lastIndex = session.spans.indices.last else {
            throw Problem(L10n.timerNotRunning)
        }
        let currentStart = session.spans[lastIndex].start
        guard newStart < currentStart, newStart >= Date(timeIntervalSince1970: 0) else {
            throw Problem(L10n.checkTimes)
        }
        if lastIndex > 0, let priorEnd = session.spans[lastIndex - 1].end, newStart < priorEnd {
            throw Problem(L10n.overlap(candidate.name(project), candidate.name(project), newStart))
        }
        let stamp = max(now, candidate.lastSeen ?? now)
        let shiftedRange = DateInterval(start: newStart, end: max(currentStart, stamp))
        if candidate.version == 1, candidate.parallelEnabled != false,
           candidate.sessions.contains(where: { other in
               other.id != session.id && other.project != project &&
               other.seconds(at: stamp, in: shiftedRange) > 0
           }) {
            candidate.version = 2
        }
        session.spans[lastIndex].start = newStart
        values[timerIndex].session = session
        candidate.install(values, at: stamp)
        try candidate.validate(now: stamp)
        self = candidate
    }

    var hasSleepPausedTimers: Bool {
        timers.contains { $0.session?.pause == .sleep }
    }

    /// Resumes every timer currently paused due to system sleep.
    mutating func resumeSleepPaused(at date: Date) throws {
        let projects = timers.filter { $0.session?.pause == .sleep }.map(\.project)
        guard !projects.isEmpty else { return }
        var candidate = self
        for project in projects {
            try candidate.startAlongside(project, at: date)
        }
        try candidate.validate(now: date)
        self = candidate
    }

    /// Finishes every timer currently paused due to system sleep.
    mutating func finishSleepPaused(at date: Date) throws {
        let projects = timers.filter { $0.session?.pause == .sleep }.map(\.project)
        guard !projects.isEmpty else { return }
        var candidate = self
        for project in projects {
            try candidate.finishTimer(project, at: date)
        }
        try candidate.validate(now: date)
        self = candidate
    }

    /// Updates the note on an active (running or paused) session.
    mutating func setActiveNote(_ note: String, for project: UUID?) {
        let clean = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if current?.project == project, current != nil {
            current?.note = clean
            return
        }
        guard var extra = additional,
              let index = extra.firstIndex(where: { $0.session?.project == project }) else { return }
        extra[index].session?.note = clean
        additional = extra
    }

    /// Finishes every other active project timer and focuses solely on `project`.
    @discardableResult
    mutating func switchTo(_ project: UUID?, at date: Date) throws -> SwitchUndo? {
        guard project == nil || visible.contains(where: { $0.id == project }) else {
            throw Problem(L10n.unavailable)
        }
        if parallelEnabled == false && additional == nil {
            return try select(project, at: date)
        }
        let previous = self
        let otherTimers = timers.filter { $0.project != project }
        let previousHistoryCount = history.count
        for other in otherTimers {
            try finishTimer(other.project, at: date)
        }
        // If an other timer hit its Pomodoro deadline during finishTimer and entered rest, finish that break too.
        for remaining in timers where remaining.project != project {
            try finishTimer(remaining.project, at: date)
        }
        try startAlongside(project, at: date)
        guard !otherTimers.isEmpty,
              let afterID = current?.id,
              current?.project == project,
              current?.running == true else {
            return nil
        }
        let representative = otherTimers.compactMap(\.session).first
            ?? Session(project: otherTimers[0].project, spans: [])
        let addedHistoryIDs = history.dropFirst(previousHistoryCount).map(\.id)
        return SwitchUndo(
            before: representative,
            afterID: afterID,
            date: date,
            finishedCount: otherTimers.count,
            finishedSessionIDs: addedHistoryIDs,
            previousLedger: previous
        )
    }

    /// Extends an active Pomodoro focus round by `seconds` (default +5 min).
    mutating func extendPomodoroFocus(for project: UUID?, by seconds: TimeInterval = 300) {
        guard plan.enabled, seconds.isFinite, seconds > 0 else { return }
        var values = timers
        guard let index = values.firstIndex(where: { $0.project == project && $0.session != nil }) else { return }
        values[index].extraSeconds = (values[index].extraSeconds ?? 0) + seconds
        if index == 0 {
            plan.extraSeconds = values[0].extraSeconds
        } else if var extra = additional, index - 1 < extra.count {
            extra[index - 1].extraSeconds = values[index].extraSeconds
            additional = extra
        }
    }

    /// Reopens the just-completed Pomodoro session for a resting project so elapsed post-bell work time
    /// is counted continuously as focus, and extends the round by `extensionSeconds` from `date`.
    @discardableResult
    mutating func absorbBreakIntoFocus(
        for project: UUID?,
        adding extensionSeconds: TimeInterval = 300,
        at date: Date
    ) throws -> Bool {
        guard plan.enabled, extensionSeconds.isFinite, extensionSeconds > 0 else { return false }
        var values = timers
        guard let index = values.firstIndex(where: { $0.project == project && $0.rest != nil }),
              let rest = values[index].rest else { return false }
        let breakDuration = TimeInterval((rest.isLong ? plan.longMinutes : plan.shortMinutes) * 60)
        let restStart = rest.end.addingTimeInterval(-breakDuration)
        guard date >= restStart else { throw Problem(L10n.clockChanged) }

        var timer = values.remove(at: index)
        let reopened: Session
        if let hIndex = history.lastIndex(where: { session in
            guard session.project == project, let end = session.spans.last?.end else { return false }
            return abs(end.timeIntervalSince(restStart)) < 0.001
        }) {
            var session = history.remove(at: hIndex)
            session.spans[session.spans.count - 1].end = nil
            session.pause = nil
            reopened = session
        } else {
            reopened = Session(project: project, spans: [Span(start: restStart)])
        }

        let elapsedNow = reopened.seconds(at: date)
        let neededExtra: TimeInterval?
        if elapsedNow + extensionSeconds > plan.duration {
            neededExtra = max(0, elapsedNow - plan.duration) + extensionSeconds
        } else {
            neededExtra = nil
        }

        timer.session = reopened
        timer.rest = nil
        timer.completed = (timer.completed - 1 + plan.rounds) % plan.rounds
        timer.extraSeconds = neededExtra
        values.insert(timer, at: 0)
        install(values, at: date)
        try validate()
        return true
    }
}
