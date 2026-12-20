import Foundation

struct Problem: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct Project: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var archived = false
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
    var lastSeen: Date?
    var pomodoro: Pomodoro?
    var showName = false
    var shortcuts: [String: Shortcut] = [:]

    var visible: [Project] { projects.filter { !$0.archived } }
    var sessions: [Session] { history + (current.map { [$0] } ?? []) }
    func name(_ id: UUID?) -> String { projects.first { $0.id == id }?.name ?? L10n.unassigned }
    func total(at date: Date, in range: DateInterval) -> TimeInterval {
        sessions.reduce(0) { $0 + $1.seconds(at: date, in: range) }
    }

    @discardableResult
    mutating func saveProject(_ name: String, id: UUID? = nil) throws -> UUID {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        guard (1...80).contains(clean.count), clean != Self.legacyUnassignedName,
              clean.rangeOfCharacter(from: .controlCharacters) == nil else {
            throw Problem(L10n.invalidName)
        }
        if let other = projects.first(where: { $0.id != id && $0.name.caseInsensitiveCompare(clean) == .orderedSame }) {
            throw Problem(other.archived ? L10n.alreadyArchived : L10n.duplicateName)
        }
        if let id {
            guard let i = projects.firstIndex(where: { $0.id == id }) else { throw Problem(L10n.missingProject) }
            projects[i].name = clean
            return id
        }
        let p = Project(name: clean)
        projects.append(p)
        return p.id
    }

    mutating func archive(_ id: UUID) throws {
        guard let i = projects.firstIndex(where: { $0.id == id }) else { return }
        guard current?.project != id, plan.rest?.project != id else { throw Problem(L10n.finishProject) }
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
        guard current?.id == item.afterID, current?.running == true,
              history.last?.id == item.before.id, (0..<10).contains(date.timeIntervalSince(item.date)) else {
            throw Problem(L10n.undoExpired)
        }
        history.removeLast()
        current = item.before
        lastSeen = item.before.running ? date : nil
        try completeIfDue(at: date)
    }

    mutating func pause(_ reason: Pause, at date: Date) throws {
        if try completeIfDue(at: date) { return }
        guard var s = current, s.running else { return }
        try s.close(at: date)
        s.pause = reason
        current = s
        lastSeen = nil
    }

    mutating func finish(at date: Date) throws {
        if try completeIfDue(at: date) { return }
        try closeSession(at: date)
        if plan.enabled { plan.reset() }
    }

    mutating func closeSession(at date: Date) throws {
        guard var s = current else { return }
        try s.close(at: date)
        s.pause = nil
        history.append(s)
        current = nil
        lastSeen = nil
    }

    func validate(backup: Bool = false, now: Date = Date()) throws {
        guard version == 1, !backup || !timerInUse else { throw Problem(L10n.invalidBackup) }
        try pomodoro?.validate(in: self)
        let pids = Set(projects.map(\.id))
        let invalid = Problem(L10n.invalidFile)
        guard pids.count == projects.count, Set(sessions.map(\.id)).count == sessions.count,
              current?.project == nil || visible.contains(where: { $0.id == current?.project }),
              history.allSatisfy({ $0.pause == nil }),
              (current?.running == true) == (lastSeen != nil) else { throw invalid }
        var check = Ledger()
        for p in projects {
            guard p.name == p.name.trimmingCharacters(in: .whitespacesAndNewlines) else { throw invalid }
            try check.saveProject(p.name)
        }
        let allowed = Set(visible.map { $0.id.uuidString } + ["panel","pause","end"])
        var pairs = Set<[UInt32]>()
        for (key, value) in shortcuts {
            guard allowed.contains(key), value.flags & 0x1900 != 0, value.flags & ~UInt32(0x1B00) == 0,
                  value.code < 128, !value.label.isEmpty, value.label.count <= 32,
                  pairs.insert([value.code,value.flags]).inserted else { throw invalid }
        }
        var periods: [(Span,String)] = []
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
                    guard current?.id == s.id, i == s.spans.count-1, s.pause == nil,
                          let seen = lastSeen, seen >= span.start else { throw invalid }
                }
                if span.end != span.start { periods.append((span, name(s.project))) }
                prior = span.end
            }
            if s.id == current?.id && !s.running && s.pause == nil { throw invalid }
        }
        periods.sort { $0.0.start < $1.0.start }
        for (a,b) in zip(periods, periods.dropFirst()) where (a.0.end ?? .distantFuture) > b.0.start {
            throw Problem(L10n.overlap(a.1, b.1, b.0.start))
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
