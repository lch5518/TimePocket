import Foundation

struct Pomodoro: Codable, Equatable {
    struct Rest: Codable, Equatable {
        let project: UUID?
        let end: Date
        let isLong: Bool
    }

    var enabled = false
    var focusMinutes = 50
    var shortMinutes = 10
    var longMinutes = 15
    var rounds = 4
    var sound = true
    var completed = 0
    var rest: Rest?
    // Optional so v1.1.2–v1.5 SQLite records and JSON backups still decode.
    var defaultsRevision: Int? = 2
    var extraSeconds: TimeInterval?

    var duration: TimeInterval { TimeInterval(focusMinutes) * 60 }
    var effectiveDuration: TimeInterval { duration + max(0, extraSeconds ?? 0) }
    var roundLabel: String { "\(completed + 1)/\(rounds)" }

    mutating func reset() {
        completed = 0
        rest = nil
        extraSeconds = nil
    }

    mutating func beginRest(after date: Date, project: UUID?) {
        completed += 1
        let long = completed == rounds
        if long { completed = 0 }
        let minutes = long ? longMinutes : shortMinutes
        rest = Rest(project: project, end: date.addingTimeInterval(TimeInterval(minutes * 60)), isLong: long)
        extraSeconds = nil
    }

    func validate(in ledger: Ledger) throws {
        guard (1...120).contains(focusMinutes), (1...60).contains(shortMinutes),
              (1...90).contains(longMinutes), (2...8).contains(rounds),
              (0..<rounds).contains(completed),
              completed == 0 || (enabled && ledger.timerInUse) else { throw Problem(L10n.invalidFile) }
        if let extraSeconds {
            guard extraSeconds.isFinite, extraSeconds > 0, enabled, ledger.current != nil else {
                throw Problem(L10n.invalidFile)
            }
        }
        if let rest {
            guard enabled, ledger.current == nil, rest.isLong == (completed == 0),
                  rest.project == nil || ledger.visible.contains(where: { $0.id == rest.project }) else {
                throw Problem(L10n.invalidFile)
            }
        }
    }
}

extension Ledger {
    // Missing from v1.0 data. The default remains the original count-up timer.
    var plan: Pomodoro {
        get { pomodoro ?? Pomodoro() }
        set { pomodoro = newValue }
    }
    var timerInUse: Bool { current != nil || plan.rest != nil }

    /// Upgrade only the original duration pair, and never change an active cycle.
    mutating func upgradePomodoroDefaults() {
        guard var old = pomodoro, old.defaultsRevision == nil, !timerInUse else { return }
        if old.focusMinutes == 25 && old.shortMinutes == 5 {
            old.focusMinutes = 50
            old.shortMinutes = 10
        }
        old.defaultsRevision = 2
        pomodoro = old
    }

    var focusEnd: Date? { timers.first?.deadline(plan: plan) }

    @discardableResult
    mutating func completeIfDue(at date: Date) throws -> Bool {
        try !advanceTimers(at: date).isEmpty
    }
}
