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
    // Optional so v1.1.2 SQLite records and JSON backups still decode.
    var defaultsRevision: Int? = 2

    var duration: TimeInterval { TimeInterval(focusMinutes) * 60 }
    var roundLabel: String { "\(completed + 1)/\(rounds)" }

    mutating func reset() {
        completed = 0
        rest = nil
    }

    mutating func beginRest(after date: Date, project: UUID?) {
        completed += 1
        let long = completed == rounds
        if long { completed = 0 }
        let minutes = long ? longMinutes : shortMinutes
        rest = Rest(project: project, end: date.addingTimeInterval(TimeInterval(minutes * 60)), isLong: long)
    }

    func validate(in ledger: Ledger) throws {
        guard (1...120).contains(focusMinutes), (1...60).contains(shortMinutes),
              (1...90).contains(longMinutes), (2...8).contains(rounds),
              (0..<rounds).contains(completed),
              completed == 0 || (enabled && ledger.timerInUse) else { throw Problem(L10n.invalidFile) }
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

    var focusEnd: Date? {
        guard plan.enabled, let s = current, s.running, let start = s.spans.last?.start else { return nil }
        // Closed spans count toward the goal. Gaps between spans never do.
        return start.addingTimeInterval(max(0, plan.duration - s.seconds(at: start)))
    }

    @discardableResult
    mutating func completeIfDue(at date: Date) throws -> Bool {
        guard let end = focusEnd, date >= end, let session = current else { return false }
        try closeSession(at: end)
        plan.beginRest(after: end, project: session.project)
        return true
    }
}
