import XCTest
@testable import TimePocket

final class ParallelTimerTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_700_000_000)

    func testStartThreePauseResumeFinishAndNoDuplicate() throws {
        var ledger = Ledger()
        let a = try ledger.saveProject("A")
        let b = try ledger.saveProject("B")
        try ledger.startAlongside(a, at: base)
        let id = ledger.current?.id
        try ledger.startAlongside(b, at: base + 10)
        try ledger.startAlongside(nil, at: base + 12)
        try ledger.startAlongside(a, at: base + 14)
        XCTAssertEqual(ledger.current?.id, id)
        XCTAssertEqual(ledger.runningCount, 3)
        XCTAssertEqual(ledger.current?.spans.count, 1)
        XCTAssertTrue(ledger.history.isEmpty)
        try ledger.toggleTimer(a, at: base + 20)
        XCTAssertEqual(ledger.runningCount, 2)
        XCTAssertTrue(ledger.current?.running == true)
        XCTAssertEqual(ledger.timer(for: a)?.session?.pause, .manual)
        XCTAssertThrowsError(try ledger.archive(b))
        XCTAssertThrowsError(try ledger.archive(a))
        try ledger.toggleTimer(a, at: base + 35)
        try ledger.finishTimer(b, at: base + 45)
        XCTAssertEqual(ledger.history.first?.seconds(at: base), 35)
        XCTAssertEqual(ledger.runningCount, 2)
        try ledger.finishTimer(nil, at: base + 50)
        try ledger.finishTimer(a, at: base + 60)
        XCTAssertEqual(ledger.history.last?.spans.count, 2)
        XCTAssertEqual(ledger.history.last?.seconds(at: base), 45)
        XCTAssertFalse(ledger.timerInUse)
        XCTAssertNil(ledger.lastSeen)
        XCTAssertEqual(ledger.total(at: base + 60, in: Period.all.range(base)), 60)
        XCTAssertEqual(try Backup.parse(Backup.export(ledger)), ledger)
    }

    func testConcurrentPomodorosHaveIndependentDeadlinesAndBreaks() throws {
        var l = Ledger()
        l.plan = Pomodoro(enabled: true, focusMinutes: 1, shortMinutes: 1, rounds: 2)
        let a = try l.saveProject("A")
        try l.startAlongside(a, at: base)
        try l.startAlongside(nil, at: base + 20)
        XCTAssertEqual(l.nextDeadline, base + 60)
        try l.advanceTimers(at: base + 64)
        XCTAssertEqual(l.runningCount, 1)
        XCTAssertEqual(l.timer(for: a)?.rest?.end, base + 120)
        XCTAssertEqual(l.current?.seconds(at: base + 64), 44)
        try l.toggleTimer(nil, at: base + 70)
        try l.startAlongside(a, at: base + 71)
        XCTAssertEqual(l.plan.completed, 1)
        try l.toggleTimer(nil, at: base + 74)
        try l.advanceTimers(at: base + 200)
        XCTAssertEqual(l.runningCount, 0)
        XCTAssertEqual(l.timer(for: nil)?.rest?.end, base + 144)
        XCTAssertEqual(l.timer(for: a)?.rest?.isLong, true)
        XCTAssertEqual(l.history.map { $0.seconds(at: base) }, [60, 60, 60])
        XCTAssertThrowsError(try Backup.export(l))
        try l.validate()
        let db = try Database(url: nil)
        try db.save(l)
        XCTAssertEqual(try db.load(), l)
        try l.finishTimer(a, at: base + 201)
        XCTAssertEqual(l.plan.completed, 1)
        try l.finishTimer(nil, at: base + 202)
        XCTAssertFalse(l.timerInUse)
        try l.validate()
    }

    func testSleepQuitAndReopenKeepAllProjectsPaused() throws {
        let db = try Database(url: nil)
        var l = Ledger()
        let a = try l.saveProject("A")
        try l.startAlongside(a, at: base)
        try l.startAlongside(nil, at: base + 5)
        try l.suspendAll(.sleep, at: base + 30)
        XCTAssertTrue(l.activeSessions.allSatisfy { $0.pause == .sleep })
        XCTAssertNil(l.lastSeen)
        try db.save(l)
        l = try db.load()
        try l.startAlongside(nil, at: base + 300)
        try l.suspendAll(.quit, at: base + 307)
        try db.save(l)
        let restored = try db.load()
        XCTAssertEqual(restored.timer(for: a)?.session?.pause, .sleep)
        XCTAssertEqual(restored.timer(for: nil)?.session?.pause, .quit)
        XCTAssertEqual(restored.runningCount, 0)
        XCTAssertEqual(restored.total(at: base + 400, in: Period.all.range(base)), 37)
        XCTAssertThrowsError(try Backup.export(restored))
    }

    func testDailyAndDashboardDeduplicateMidnightAndGaps() throws {
        let midnight = Calendar.current.startOfDay(for: base)
        let a = UUID(), b = UUID()
        let sessions = [
            Session(project: a, spans: [Span(start: midnight - 90, end: midnight + 60),
                                        Span(start: midnight + 150, end: midnight + 180)]),
            Session(project: b, spans: [Span(start: midnight - 30, end: midnight + 90)]),
            Session(project: nil, spans: [Span(start: midnight + 20, end: midnight + 55)])
        ]
        let all = FocusHistory(sessions: sessions, scope: .all, period: .day, anchor: midnight,
                               now: midnight + 180, focusTime: midnight + 180)
        XCTAssertEqual(all.totals.seconds, 120)
        XCTAssertEqual(all.totals.projectSeconds, 215)
        XCTAssertEqual(all.totals.count, 3)
        XCTAssertEqual(all.average, 215.0 / 3)
        XCTAssertEqual(all.previous, 90)
        XCTAssertEqual(all.lifetime, 210)
        XCTAssertEqual(all.days.suffix(2).map(\.seconds), [90, 120])
        let selected = FocusHistory(sessions: sessions, scope: .project(a), period: .day, anchor: midnight,
                                    now: midnight + 180, focusTime: midnight + 180)
        XCTAssertEqual(selected.totals.seconds, 90)
        XCTAssertEqual(selected.allProjects.projectSeconds, 215)
    }

    func testCorruptDuplicateAndOverlapsAreRejectedWithinOneProject() throws {
        var l = Ledger()
        let a = try l.saveProject("A")
        try l.startAlongside(a, at: base)
        try l.startAlongside(nil, at: base + 2)
        try l.validate()
        var duplicate = l
        duplicate.additional?[0].session?.project = nil
        XCTAssertThrowsError(try duplicate.validate())
        var conflict = l
        conflict.history = [Session(project: a, spans: [Span(start: base + 4, end: base + 7)])]
        XCTAssertThrowsError(try conflict.validate())
        l.parallelEnabled = false
        XCTAssertThrowsError(try l.validate())
    }

    @MainActor
    func testStoreDefaultAndFailedParallelWriteAreAtomic() throws {
        let db = try Database(url: nil)
        let store = try FocusStore(db)
        XCTAssertTrue(store.parallel)
        try store.select(nil, newName: "One")
        let original = store.ledger
        try db.exec("CREATE TRIGGER fail BEFORE INSERT ON app_state BEGIN SELECT RAISE(ABORT, 'full'); END;")
        XCTAssertThrowsError(try store.select(nil, newName: "Two"))
        XCTAssertEqual(store.ledger, original)
        XCTAssertEqual(try db.load(), original)
        try db.exec("DROP TRIGGER fail")
        try store.select(nil, newName: "Two")
        XCTAssertEqual(store.ledger.runningCount, 2)
        XCTAssertNil(store.pending)
        try store.finish(store.ledger.projects[0].id)
        XCTAssertEqual(store.ledger.runningCount, 1)
        XCTAssertNotNil(store.justSaved)
        XCTAssertEqual(try db.load(), store.ledger)
    }

    @MainActor
    func testCrashRecoveryClosesOnlyRunningSessions() throws {
        let db = try Database(url: nil)
        var l = Ledger()
        let a = try l.saveProject("A"), b = try l.saveProject("B")
        try l.startAlongside(a, at: base)
        try l.startAlongside(b, at: base + 10)
        try l.toggleTimer(b, at: base + 15)
        try l.startAlongside(nil, at: base + 20)
        l.lastSeen = base + 40
        try db.save(l)
        let restored = try FocusStore(db)
        XCTAssertEqual(restored.recovery, base + 40)
        XCTAssertThrowsError(try restored.resolve(base + 18))
        try restored.resolve(base + 50)
        XCTAssertNil(restored.recovery)
        XCTAssertEqual(restored.ledger.history.count, 2)
        XCTAssertEqual(restored.ledger.current?.pause, .manual)
        XCTAssertEqual(restored.ledger.runningCount, 0)
        XCTAssertEqual(try db.load(), restored.ledger)
    }
}

extension ParallelTimerTests {
    @MainActor
    func testNewOverlapFromHistoryEditMigratesOnlyWhenNeeded() throws {
        let db = try Database(url: nil)
        var ledger = Ledger()
        let a = try ledger.saveProject("A")
        try ledger.select(a, at: base)
        try ledger.finish(at: base + 100)
        try ledger.select(nil, at: base + 120)
        try ledger.finish(at: base + 140)
        try db.save(ledger)
        let store = try FocusStore(db)
        var changed = ledger.history[1]
        changed.note = "Updated"
        try store.replace(changed)
        XCTAssertEqual(store.ledger.version, 1)
        changed.spans[0].start = base + 50
        try store.replace(changed)
        XCTAssertEqual(store.ledger.version, 2)
        XCTAssertEqual(store.ledger.total(at: base + 150, in: Period.all.range(base)), 140)
        changed.project = a
        XCTAssertThrowsError(try store.replace(changed))
        XCTAssertEqual(try db.load(), store.ledger)
    }

    @MainActor
    func testEarlierSecondaryDeadlineFiresAndPrimaryStillTicks() throws {
        let db = try Database(url: nil)
        let store = try FocusStore(db)
        var ledger = Ledger()
        let a = try ledger.saveProject("A")
        ledger.plan = Pomodoro(enabled: true, focusMinutes: 1)
        try ledger.startAlongside(a, at: base)
        try ledger.startAlongside(nil, at: base + 20)
        try store.commit(ledger, at: base + 20, uptime: 0)
        var sounds = 0
        store.playChime = { sounds += 1 }
        store.tick(at: base + 65, uptime: 45)
        XCTAssertEqual(store.ledger.runningCount, 1)
        XCTAssertEqual(store.countdown, "00:15")
        XCTAssertEqual(store.ledger.timer(for: a)?.rest?.end, base + 660)
        XCTAssertEqual(sounds, 1)
        store.tick(at: base + 81, uptime: 61)
        XCTAssertEqual(store.ledger.runningCount, 0)
        XCTAssertEqual(sounds, 2)
        XCTAssertEqual(try db.load(), store.ledger)
    }

    @MainActor
    func testPauseShortcutAndControlledStayPinnedToPausedTimer() throws {
        let db = try Database(url: nil)
        let store = try FocusStore(db)
        try store.select(nil, newName: "Alpha")
        let a = try XCTUnwrap(store.ledger.projects.first?.id)
        try store.select(nil, newName: "Beta")
        let b = try XCTUnwrap(store.ledger.projects.last?.id)

        XCTAssertEqual(store.ledger.runningCount, 2)
        XCTAssertEqual(store.controlled?.project, b)

        // Press 1: pauses B, promotes A in ledger, but keeps controlled pinned to paused B.
        try store.toggle()
        XCTAssertEqual(store.ledger.current?.project, a)
        XCTAssertTrue(store.ledger.current?.running == true)
        XCTAssertEqual(store.controlled?.project, b)
        XCTAssertEqual(store.controlled?.running, false)

        // Press 2: resumes B instead of pausing A.
        try store.toggle()
        XCTAssertEqual(store.ledger.runningCount, 2)
        XCTAssertEqual(store.controlled?.project, b)
        XCTAssertEqual(store.controlled?.running, true)

        // Pause B again, then explicitly select already-running A -> pin clears to A.
        try store.toggle()
        XCTAssertEqual(store.controlled?.project, b)
        try store.select(a)
        XCTAssertEqual(store.controlled?.project, a)
        XCTAssertEqual(store.controlled?.running, true)

        // Now toggle pauses A, and finish saves paused A while leaving paused B intact.
        try store.toggle()
        XCTAssertEqual(store.controlled?.project, a)
        XCTAssertEqual(store.controlled?.running, false)
        try store.finish()
        XCTAssertNil(store.ledger.timer(for: a))
        XCTAssertEqual(store.controlled?.project, b)
        XCTAssertEqual(store.controlled?.running, false)
        try store.ledger.validate()
    }
}
