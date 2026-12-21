import Foundation
import Combine

@MainActor
final class FocusStore: ObservableObject {
    private let db: Database
    private let menuBarDefaults: UserDefaults
    @Published private(set) var ledger: Ledger
    @Published private(set) var now = Date()
    @Published private(set) var pending: SwitchUndo?
    @Published private(set) var recovery: Date?
    @Published var message: String?
    @Published var justSaved: UUID?
    private var savedUntil = Date.distantPast
    private var uptime = ProcessInfo.processInfo.systemUptime
    // Device preferences are independent of focus records and shared backups.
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
    var hide: () -> Void = {}
    var reveal: () -> Void = {}
    var records: (UUID?) -> Void = { _ in }
    var settings: (UUID?) -> Void = { _ in }
    var updateKeys: ([String: Shortcut]) throws -> Void = { _ in }

    init(_ db: Database, menuBarDefaults: UserDefaults = .standard) throws {
        self.db = db
        self.menuBarDefaults = menuBarDefaults
        menuBarTimeMode = MenuBarTimeMode.read(from: menuBarDefaults)
        var state = try db.load()
        let previous = state
        state.upgradePomodoroDefaults()
        if state != previous { try db.save(state) }
        ledger = state
        if state.current?.running == true { recovery = state.lastSeen }
    }

    var time: Date { min(recovery ?? now, ledger.focusEnd ?? .distantFuture) }
    var ready: Bool { ledger.plan.rest.map { now >= $0.end } ?? false }
    var countdown: String? {
        if let rest = ledger.plan.rest { return Clock.countdown(rest.end.timeIntervalSince(now)) }
        guard ledger.plan.enabled, ledger.current != nil else { return nil }
        return Clock.countdown(ledger.plan.duration - elapsed)
    }
    var elapsed: TimeInterval { ledger.current?.seconds(at: time) ?? 0 }
    var today: Totals { Totals(ledger.sessions, now: time, range: Period.day.range(now)) }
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

    func tick(at date: Date = Date(), uptime next: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        let delta = date.timeIntervalSince(now)
        if ledger.current?.running == true, recovery == nil,
           (delta < -1 || abs(delta - (next - uptime)) > 5) {
            recovery = now
            pending = nil
            reveal()
        }
        let breakEnded = ledger.plan.rest.map { now < $0.end && date >= $0.end } ?? false
        now = date
        uptime = next
        if breakEnded && ledger.plan.sound { playChime() }
        if let pending, !(0..<10).contains(date.timeIntervalSince(pending.date)) { self.pending = nil }
        if date >= savedUntil, justSaved != nil { justSaved = nil }
        if recovery == nil, let end = ledger.focusEnd, date >= end {
            do {
                var state = ledger
                try state.completeIfDue(at: date)
                try commit(state, at: date, uptime: next)
                return
            } catch {
                recovery = end
                pending = nil
                message = error.localizedDescription
                reveal()
            }
        }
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
        if validate { try proposed.validate() }
        let keysChanged = proposed.shortcuts != ledger.shortcuts
        if keysChanged { try updateKeys(proposed.shortcuts) }
        do { try db.save(proposed) }
        catch {
            if keysChanged { try? updateKeys(ledger.shortcuts) }
            throw error
        }
        let beganBreak = ledger.plan.rest == nil && proposed.plan.rest != nil
        ledger = proposed
        if invalidateUndo { pending = nil; justSaved = nil }
        now = date
        uptime = next
        if beganBreak && proposed.plan.sound { playChime() }
        message = nil
        refresh()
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

    func select(_ id: UUID?, newName: String? = nil, start: Bool = true) throws {
        guard recovery == nil else { throw Problem(L10n.savePrevious) }
        let stamp = Date()
        if newName == nil, let s = ledger.current, s.project == id, s.running,
           stamp < (ledger.focusEnd ?? .distantFuture) { return }
        var next = ledger
        var target = id
        if let newName { target = try next.saveProject(newName) }
        let undo = start ? try next.select(target, at: stamp) : nil
        try commit(next)
        pending = undo
        if start { hide() }
    }

    func toggle() throws {
        guard let s = ledger.current else { return }
        if s.running { try change { try $0.pause(.manual, at: Date()) } }
        else { try select(s.project) }
    }

    func finish() throws {
        guard ledger.timerInUse else { return }
        let id = ledger.current?.id
        try change { try $0.finish(at: Date()) }
        guard ledger.plan.rest == nil else { return }
        justSaved = id
        savedUntil = now.addingTimeInterval(4)
    }

    func undo() throws {
        guard let pending else { return }
        try change { try $0.undo(pending, at: Date()) }
    }

    func requireReview() {
        recovery = ledger.lastSeen ?? now
        pending = nil
        refresh()
        reveal()
    }

    func suspend(_ reason: Pause) throws {
        pending = nil
        guard ledger.current?.running == true, recovery == nil else { return }
        do { try change { try $0.pause(reason, at: Date()) } }
        catch {
            recovery = now
            throw error
        }
    }

    func resolve(_ end: Date) throws {
        guard recovery != nil, let start = ledger.current?.spans.last?.start else { return }
        guard end >= start, end <= max(Date(), recovery!) else { throw Problem(L10n.endAfterStart) }
        var next = ledger
        try next.finish(at: end)
        try commit(next)
        recovery = nil
        refresh()
    }

    func replace(_ session: Session?) throws {
        guard let session else { return }
        try change { state in
            guard let i = state.history.firstIndex(where: { $0.id == session.id }) else { throw Problem(L10n.sessionMissing) }
            for span in session.spans {
                guard let end = span.end, end > span.start, end <= Date() else {
                    throw Problem(L10n.invalidEnd)
                }
            }
            state.history[i] = session
        }
    }
}
