import Foundation
import Combine

@MainActor
final class FocusStore: ObservableObject {
    private let db: Database
    private let menuBarDefaults: UserDefaults
    private let autoBackup: AutoBackupService?
    @Published private(set) var ledger: Ledger
    @Published private(set) var autoBackupStatus: AutoBackupStatus
    @Published private(set) var now = Date()
    @Published private(set) var pending: SwitchUndo?
    @Published private(set) var recovery: Date?
    @Published private(set) var idleNotice: IdleNotice?
    @Published var message: String?
    @Published var justSaved: UUID?
    @Published private var pinned: HistoryScope?
    private var stagedNotes: [UUID: String] = [:]
    private var awaySince: Date?
    private var savedUntil = Date.distantPast
    private var uptime = ProcessInfo.processInfo.systemUptime
    // Device preferences are independent of focus records and shared backups.
    @Published var idleThreshold: IdleThreshold {
        didSet {
            guard oldValue != idleThreshold else { return }
            idleThreshold.save(to: menuBarDefaults)
            if idleThreshold == .off {
                awaySince = nil
                idleNotice = nil
            }
        }
    }
    @Published var iconOnly = UserDefaults.standard.bool(forKey:"TimePocket.menuBarIconOnly") {
        didSet {
            UserDefaults.standard.set(iconOnly, forKey:"TimePocket.menuBarIconOnly")
            refresh()
        }
    }
    @Published var menuBarTimeMode: MenuBarTimeMode {
        didSet {
            guard oldValue != menuBarTimeMode else { return }
            menuBarTimeMode.save(to: menuBarDefaults)
            refresh()
        }
    }
    @Published var firstSessionTipDismissed: Bool {
        didSet {
            guard oldValue != firstSessionTipDismissed else { return }
            FirstSessionOnboarding.saveDismissed(firstSessionTipDismissed, to: menuBarDefaults)
        }
    }
    @Published var language = AppLanguage.current {
        didSet {
            guard oldValue != language else { return }
            language.save(to: .standard)
            languageChanged()
        }
    }
    var languageChanged: () -> Void = {}
    var refresh: () -> Void = {}
    var playChime: () -> Void = {}
    var playBreakChime: (() -> Void)?
    var onPomodoroEvents: ([PomodoroEvent]) -> Void = { _ in }
    var requestNotifications: () -> Void = {}
    var hide: () -> Void = {}
    var reveal: () -> Void = {}
    var records: (UUID?) -> Void = { _ in }
    var settings: (UUID?) -> Void = { _ in }
    var openShortcuts: () -> Void = {}
    var adjust: (UUID?) -> Void = { _ in }
    var updateKeys: ([String: Shortcut]) throws -> Void = { _ in }
    var idleSeconds: () -> TimeInterval = { 0 }

    var autoBackupDirectory: URL? { autoBackup?.directory }

    init(_ db: Database, menuBarDefaults: UserDefaults = .standard, autoBackupDirectory: URL? = nil) throws {
        self.db = db
        self.menuBarDefaults = menuBarDefaults
        self.autoBackup = autoBackupDirectory.map { AutoBackupService(directory: $0) }
        menuBarTimeMode = MenuBarTimeMode.read(from: menuBarDefaults)
        idleThreshold = IdleThreshold.read(from: menuBarDefaults)
        firstSessionTipDismissed = FirstSessionOnboarding.isDismissed(in: menuBarDefaults)
        var state = try db.load()
        let previous = state
        state.upgradePomodoroDefaults()
        state.fixProjectColors()
        if state != previous { try db.save(state) }
        ledger = state
        autoBackupStatus = .empty
        if state.current?.running == true { recovery = state.lastSeen }
        if let autoBackup {
            if Self.hasBackupWorthyData(state) {
                _ = try? autoBackup.backupIfNeeded(state, at: now)
            }
            autoBackupStatus = autoBackup.status()
        }
    }

    func refreshAutoBackupStatus() {
        autoBackupStatus = autoBackup?.status() ?? .empty
    }

    private static func hasBackupWorthyData(_ ledger: Ledger) -> Bool {
        !ledger.projects.isEmpty || !ledger.history.isEmpty || !ledger.adjustments.isEmpty || !ledger.shortcuts.isEmpty
    }

    static let shortSessionThreshold: TimeInterval = 10

    var time: Date { min(recovery ?? now, ledger.nextDeadline ?? .distantFuture) }
    var parallel: Bool { ledger.parallelEnabled ?? true }
    var hasSleepPausedTimers: Bool { recovery == nil && ledger.hasSleepPausedTimers }
    var justSavedIsShort: Bool {
        guard let id = justSaved,
              let session = ledger.history.first(where: { $0.id == id }) else { return false }
        return session.seconds(at: now) < Self.shortSessionThreshold
    }
    var recoveringStart: Date? {
        ledger.activeSessions.filter(\.running).compactMap { $0.spans.last?.start }.max()
    }
    var ready: Bool { ledger.plan.rest.map { now >= $0.end } ?? false }
    var countdown: String? {
        if let rest = ledger.plan.rest { return Clock.countdown(rest.end.timeIntervalSince(now)) }
        guard ledger.plan.enabled, ledger.current != nil else { return nil }
        return Clock.countdown(ledger.plan.effectiveDuration - elapsed)
    }
    var elapsed: TimeInterval { ledger.current?.seconds(at: time) ?? 0 }
    var today: Totals { Totals(ledger.sessions, now: time, range: Period.day.range(now), adjustments: ledger.adjustments) }
    var menuBarCurrentTime: String {
        if ledger.plan.rest != nil { return ready ? L10n.ready : countdown ?? "" }
        return ledger.current == nil ? "" : countdown ?? Clock.full(elapsed)
    }
    var menuBarTime: String {
        menuBarTimeMode == .todayTotal ? Clock.full(today.seconds) : menuBarCurrentTime
    }
    var menuBarShowsTime: Bool {
        !iconOnly && recovery == nil && (menuBarTimeMode == .todayTotal || ledger.current?.running == true || ledger.plan.rest != nil)
    }

    func shouldShowFirstSessionTip(loginEnabled: Bool) -> Bool {
        FirstSessionOnboarding.shouldShow(
            dismissed: firstSessionTipDismissed,
            recoveryActive: recovery != nil,
            hasCompletedSession: !ledger.history.isEmpty,
            loginEnabled: loginEnabled,
            hasPanelShortcut: ledger.shortcuts["panel"] != nil
        )
    }

    func dismissFirstSessionTip() {
        firstSessionTipDismissed = true
    }

    func needsTick(at date: Date = Date()) -> Bool {
        let liveClock = ledger.runningCount > 0 || ledger.timers.contains { $0.rest != nil }
        return liveClock || pending != nil || justSaved != nil || recovery != nil
            || !Calendar.current.isDate(now, inSameDayAs: date)
    }

    func syncClock(at date: Date = Date(), uptime next: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        guard !needsTick(at: date) else { return }
        now = date
        uptime = next
    }

    func tick(at date: Date = Date(), uptime next: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        let delta = date.timeIntervalSince(now)
        if ledger.current?.running == true, recovery == nil,
           (delta < -1 || abs(delta - (next - uptime)) > 5) {
            recovery = now
            pending = nil
            reveal()
        }
        let completedBreaks = ledger.timers.compactMap(\.rest).filter { now < $0.end && date >= $0.end }
        let breakEnded = !completedBreaks.isEmpty
        let dayChanged = !Calendar.current.isDate(now, inSameDayAs: date)
        now = date
        uptime = next
        if dayChanged, let autoBackup, Self.hasBackupWorthyData(ledger) {
            _ = try? autoBackup.backupIfNeeded(ledger, at: date)
            autoBackupStatus = autoBackup.status()
        }
        if breakEnded {
            if ledger.plan.sound { (playBreakChime ?? playChime)() }
            onPomodoroEvents(completedBreaks.map { .breakCompleted(project: $0.project) })
        }
        if let pending, !(0..<10).contains(date.timeIntervalSince(pending.date)) { self.pending = nil }
        if date >= savedUntil, justSaved != nil { justSaved = nil }
        if recovery == nil, let end = ledger.nextDeadline, date >= end {
            do {
                var state = ledger
                applyStagedNotes(to: &state)
                try state.advanceTimers(at: date)
                try commit(state, at: date, uptime: next)
                if ledger.runningCount == 0 {
                    awaySince = nil
                    idleNotice = nil
                }
                return
            } catch {
                recovery = end
                pending = nil
                awaySince = nil
                idleNotice = nil
                message = error.localizedDescription
                reveal()
            }
        }
        evaluateIdle(at: date)
        if let seen = ledger.lastSeen, recovery == nil, date.timeIntervalSince(seen) >= 60 {
            do {
                var state = ledger
                state.lastSeen = date
                try db.save(state)
                ledger = state
            } catch {
                recovery = date
                message = error.localizedDescription
                reveal()
            }
        }
        refresh()
    }

    /// Never publish new UI state until SQLite has committed. Revert key registrations on failure.
    func commit(_ proposed: Ledger, validate: Bool = true, invalidateUndo: Bool = true,
                at date: Date = Date(), uptime next: TimeInterval = ProcessInfo.processInfo.systemUptime) throws {
        var proposed = proposed
        proposed.upgradePomodoroDefaults()
        proposed.fixProjectColors()
        if validate { try proposed.validate() }
        let keysChanged = proposed.shortcuts != ledger.shortcuts
        if keysChanged { try updateKeys(proposed.shortcuts) }
        do { try db.save(proposed) }
        catch {
            if keysChanged { try? updateKeys(ledger.shortcuts) }
            throw error
        }
        let previousSnapshot = ledger.completedSnapshot()
        let previousBreaks = ledger.timers.compactMap(\.rest)
        let newBreaks = proposed.timers.compactMap(\.rest).filter { !previousBreaks.contains($0) }
        let beganBreak = !newBreaks.isEmpty
        let enabledPomodoro = !ledger.plan.enabled && proposed.plan.enabled
        let activeSessionIDs = Set(proposed.activeSessions.map(\.id))
        stagedNotes = stagedNotes.filter { activeSessionIDs.contains($0.key) }
        ledger = proposed
        if let autoBackup, proposed.completedSnapshot() != previousSnapshot {
            _ = try? autoBackup.backupIfNeeded(proposed, at: date)
            autoBackupStatus = autoBackup.status()
        }
        if invalidateUndo { pending = nil; justSaved = nil }
        now = date
        uptime = next
        if enabledPomodoro { requestNotifications() }
        if beganBreak {
            if proposed.plan.sound { playChime() }
            let events = newBreaks.map { rest in
                PomodoroEvent.focusCompleted(
                    project: rest.project,
                    isLongBreak: rest.isLong,
                    breakMinutes: rest.isLong ? proposed.plan.longMinutes : proposed.plan.shortMinutes
                )
            }
            onPomodoroEvents(events)
        }
        if proposed.runningCount == 0 {
            awaySince = nil
            idleNotice = nil
        }
        message = nil
        refresh()
    }

    private func evaluateIdle(at date: Date) {
        guard ledger.runningCount > 0, recovery == nil, let threshold = idleThreshold.seconds else {
            awaySince = nil
            if ledger.runningCount == 0 || recovery != nil { idleNotice = nil }
            return
        }
        let earliestActiveSpan = ledger.activeSessions
            .filter(\.running)
            .compactMap { $0.spans.last?.start }
            .min() ?? date
        let idle = max(0, idleSeconds())
        let candidateSince = max(earliestActiveSpan, date.addingTimeInterval(-idle))
        if idle >= threshold && date.timeIntervalSince(candidateSince) >= threshold {
            if awaySince == nil || candidateSince < awaySince! {
                awaySince = candidateSince
            }
        } else if let since = awaySince, idle < min(15, threshold / 2) {
            awaySince = nil
            if idleNotice == nil && date.timeIntervalSince(since) >= threshold {
                idleNotice = IdleNotice(since: since, returnedAt: date)
                reveal()
            }
        }
    }

    func keepIdleTime() {
        awaySince = nil
        idleNotice = nil
    }

    func discardIdleTime(keepRunning: Bool) throws {
        guard let notice = idleNotice else { return }
        let stamp = now
        var next = ledger
        applyStagedNotes(to: &next)
        try next.trimIdleFromRunning(since: notice.since, resumingAt: notice.returnedAt, at: stamp, keepRunning: keepRunning)
        try commit(next, at: stamp, uptime: uptime)
        awaySince = nil
        idleNotice = nil
    }

    func moveIdleTime(to targetProject: UUID?, keepRunning: Bool = true) throws {
        guard recovery == nil else { throw Problem(L10n.needsReview) }
        guard let notice = idleNotice else { return }
        let stamp = now
        var next = ledger
        applyStagedNotes(to: &next)
        try next.moveIdleTime(
            since: notice.since,
            resumingAt: notice.returnedAt,
            to: targetProject,
            at: stamp,
            keepRunning: keepRunning
        )
        try commit(next, at: stamp, uptime: uptime)
        awaySince = nil
        idleNotice = nil
    }

    func shiftRunningStart(for project: UUID?, by secondsEarlier: TimeInterval, at date: Date = Date()) throws {
        guard recovery == nil else { throw Problem(L10n.needsReview) }
        var next = ledger
        applyStagedNotes(to: &next)
        try next.shiftRunningStart(for: project, by: secondsEarlier, at: date)
        try commit(next, at: date)
    }

    @discardableResult
    func addCompletedSession(project: UUID?, start: Date, end: Date, note: String, at now: Date = Date()) throws -> Session {
        guard recovery == nil else { throw Problem(L10n.needsReview) }
        var next = ledger
        let created = try next.addCompletedSession(project: project, start: start, end: end, note: note, now: now)
        try commit(next, at: now)
        return created
    }

    func resumeSleepPaused(at date: Date = Date()) throws {
        guard recovery == nil else { throw Problem(L10n.needsReview) }
        guard ledger.hasSleepPausedTimers else { return }
        var next = ledger
        applyStagedNotes(to: &next)
        try next.resumeSleepPaused(at: date)
        try commit(next, at: date)
        pinned = nil
    }

    func finishSleepPaused(at date: Date = Date()) throws {
        guard recovery == nil else { throw Problem(L10n.needsReview) }
        let sleepSessionIDs = ledger.timers.compactMap { $0.session?.pause == .sleep ? $0.session?.id : nil }
        guard !sleepSessionIDs.isEmpty else { return }
        var next = ledger
        applyStagedNotes(to: &next)
        try next.finishSleepPaused(at: date)
        try commit(next, at: date)
        if case .project(let id)? = pinned, ledger.timer(for: id) == nil { pinned = nil }
        if sleepSessionIDs.count == 1, let id = sleepSessionIDs.first,
           ledger.history.contains(where: { $0.id == id }) {
            justSaved = id
            savedUntil = now.addingTimeInterval(10)
        }
    }

    func discardJustSaved() throws {
        guard let id = justSaved else { return }
        try deleteSession(id)
        justSaved = nil
    }

    func change(_ work: (inout Ledger) throws -> Void) throws {
        guard recovery == nil else { throw Problem(L10n.needsReview) }
        var next = ledger
        try work(&next)
        try commit(next)
    }

    func perform(_ work: () throws -> Void) {
        do { try work() }
        catch { message = error.localizedDescription; reveal() }
    }

    func draftNote(for session: Session) -> String {
        stagedNotes[session.id] ?? session.note
    }

    func stageNote(_ text: String, for session: Session) {
        stagedNotes[session.id] = text
        objectWillChange.send()
    }

    private func applyStagedNotes(to state: inout Ledger) {
        guard !stagedNotes.isEmpty else { return }
        for active in state.activeSessions {
            if let staged = stagedNotes[active.id] {
                state.setActiveNote(staged, for: active.project)
            }
        }
    }

    func flushStagedNote(for session: Session) {
        guard let staged = stagedNotes[session.id] else { return }
        let clean = staged.trimmingCharacters(in: .whitespacesAndNewlines)
        stagedNotes.removeValue(forKey: session.id)
        guard ledger.timer(for: session.project)?.session?.note != clean else { return }
        perform {
            try change { $0.setActiveNote(clean, for: session.project) }
        }
    }

    func switchTo(_ id: UUID?, at date: Date = Date()) throws {
        guard recovery == nil else { throw Problem(L10n.savePrevious) }
        pinned = nil
        var next = ledger
        applyStagedNotes(to: &next)
        let undo = try next.switchTo(id, at: date)
        try commit(next, at: date)
        pending = undo
    }

    func select(_ id: UUID?, newName: String? = nil, start: Bool = true) throws {
        guard recovery == nil else { throw Problem(L10n.savePrevious) }
        pinned = nil
        let stamp = Date()
        if newName == nil, let s = ledger.current, s.project == id, s.running,
           stamp < (ledger.focusEnd ?? .distantFuture) { return }
        var next = ledger
        applyStagedNotes(to: &next)
        var target = id
        if let newName { target = try next.saveProject(newName) }
        var undo: SwitchUndo?
        if start {
            if parallel { try next.startAlongside(target, at: stamp) }
            else { undo = try next.select(target, at: stamp) }
        }
        try commit(next)
        pending = undo
        if start && !parallel { hide() }
    }

    /// Keeps global pause/resume, finish and History live controls focused on the timer just paused.
    var controlled: ProjectTimer? {
        if case .project(let id)? = pinned, let t = ledger.timer(for: id), t.session != nil, !t.running {
            return t
        }
        return ledger.timers.first
    }

    func toggle() throws {
        guard let timer = controlled, timer.session != nil else { return }
        try toggle(timer.project)
    }

    func toggle(_ project: UUID?) throws {
        try change { try $0.toggleTimer(project, at: Date()) }
        pinned = ledger.timer(for: project)?.session?.pause == .manual ? .project(project) : nil
    }

    func finish() throws {
        guard let timer = controlled else { return }
        try finish(timer.project)
    }

    func finish(_ project: UUID?, at date: Date = Date()) throws {
        guard let timer = ledger.timer(for: project) else { return }
        guard recovery == nil else { throw Problem(L10n.needsReview) }
        var next = ledger
        applyStagedNotes(to: &next)
        try next.finishTimer(project, at: date)
        try commit(next, at: date)
        if pinned == .project(project) { pinned = nil }
        guard let id = timer.session?.id, ledger.timer(for: project) == nil else { return }
        justSaved = id
        savedUntil = now.addingTimeInterval(10)
    }

    func undo(at date: Date = Date()) throws {
        guard recovery == nil else { throw Problem(L10n.needsReview) }
        guard let pending else { return }
        var next = ledger
        try next.undo(pending, at: date)
        try commit(next, at: date)
    }

    func extendPomodoro(for project: UUID?, by seconds: TimeInterval = 300) throws {
        guard recovery == nil else { throw Problem(L10n.needsReview) }
        var next = ledger
        next.extendPomodoroFocus(for: project, by: seconds)
        try commit(next, at: now, uptime: uptime)
    }

    func absorbBreakIntoFocus(
        for project: UUID?,
        adding extensionSeconds: TimeInterval = 300,
        at date: Date? = nil
    ) throws {
        guard recovery == nil else { throw Problem(L10n.needsReview) }
        let stamp = date ?? now
        let nextUptime = date.map { uptime + max(0, $0.timeIntervalSince(now)) } ?? uptime
        var next = ledger
        applyStagedNotes(to: &next)
        guard try next.absorbBreakIntoFocus(for: project, adding: extensionSeconds, at: stamp) else { return }
        try commit(next, at: stamp, uptime: nextUptime)
    }

    func requireReview() {
        recovery = ledger.lastSeen ?? now
        pending = nil
        refresh()
        reveal()
    }

    func suspend(_ reason: Pause) throws {
        pending = nil
        awaySince = nil
        idleNotice = nil
        guard ledger.current?.running == true, recovery == nil else { return }
        do {
            try change {
                applyStagedNotes(to: &$0)
                try $0.suspendAll(reason, at: Date())
            }
        }
        catch {
            recovery = now
            throw error
        }
    }

    func resolve(_ end: Date) throws {
        guard recovery != nil, let start = recoveringStart else { return }
        guard end >= start, end <= max(Date(), recovery!) else { throw Problem(L10n.endAfterStart) }
        var next = ledger
        try next.resolveRunning(at: end)
        try commit(next)
        recovery = nil
        refresh()
    }

    func replace(_ session: Session?) throws {
        guard let session else { return }
        try change { state in
            guard let i = state.history.firstIndex(where: { $0.id == session.id }) else { throw Problem(L10n.sessionMissing) }
            let original = state.history[i]
            let stamp = Date()
            for span in session.spans {
                guard let end = span.end, end > span.start, end <= stamp else {
                    throw Problem(L10n.invalidEnd)
                }
                let interval = DateInterval(start: span.start, end: end)
                if state.version == 1, state.parallelEnabled != false,
                   state.sessions.contains(where: { other in
                       other.id != session.id && other.project != session.project &&
                       other.seconds(at: stamp, in: interval) > 0
                   }) {
                    state.version = 2
                }
            }
            state.history[i] = session
            let days = Ledger.coveredDays(of: original, at: stamp)
                .union(Ledger.coveredDays(of: session, at: stamp))
            state.trimOrphanedSubtractions(for: [original.project, session.project], on: days, at: stamp)
        }
    }

    func deleteSession(_ id: UUID) throws {
        try change { state in
            guard let i = state.history.firstIndex(where: { $0.id == id }) else { return }
            let removed = state.history.remove(at: i)
            let stamp = Date()
            let days = Ledger.coveredDays(of: removed, at: stamp)
            state.trimOrphanedSubtractions(for: [removed.project], on: days, at: stamp)
        }
    }

    func addAdjustment(project: UUID?, date: Date, seconds: TimeInterval, note: String) throws {
        let stamp = Date()
        let normalizedDate = Calendar.current.isDate(date, inSameDayAs: stamp) ? min(date, stamp) : date
        let adjustment = TimeAdjustment(
            project: project,
            date: normalizedDate,
            seconds: seconds,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            createdAt: stamp
        )
        try change { try $0.addAdjustment(adjustment, now: stamp) }
    }

    func deleteAdjustment(_ id: UUID) throws {
        try change { $0.deleteAdjustment(id) }
    }
}
