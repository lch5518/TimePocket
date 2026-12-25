import XCTest
@testable import TimePocket

final class TrustRecoveryTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_750_000_000)

    // MARK: - 1. Shift Running Timer Start Earlier

    func testShiftRunningStartValidAndRejectsPausedOrInvalid() throws {
        var ledger = Ledger()
        let dev = try ledger.saveProject("Dev")
        try ledger.select(dev, at: base + 1800)
        XCTAssertEqual(ledger.version, 1)

        // Shift 10 minutes earlier -> start moves from base+1800 to base+1200.
        try ledger.shiftRunningStart(for: dev, by: 600, at: base + 1860)
        XCTAssertEqual(ledger.current?.spans.last?.start, base + 1200)
        XCTAssertEqual(ledger.current?.seconds(at: base + 1860), 660)
        XCTAssertEqual(ledger.version, 1)
        try ledger.validate(now: base + 1860)

        // Non-positive shift and pre-epoch shift are rejected without mutating state.
        let snapshot = ledger
        XCTAssertThrowsError(try ledger.shiftRunningStart(for: dev, by: 0, at: base + 1860))
        XCTAssertThrowsError(try ledger.shiftRunningStart(for: dev, by: -60, at: base + 1860))
        XCTAssertThrowsError(try ledger.shiftRunningStart(for: dev, to: Date(timeIntervalSince1970: -10), at: base + 1860))
        XCTAssertEqual(ledger, snapshot)

        // Paused timer cannot be shifted.
        try ledger.pause(.manual, at: base + 1900)
        XCTAssertThrowsError(try ledger.shiftRunningStart(for: dev, by: 300, at: base + 1950))
        XCTAssertEqual(ledger.current?.spans.last?.start, base + 1200)
    }

    func testShiftRunningStartRejectsSameProjectAndPriorSpanOverlap() throws {
        var ledger = Ledger()
        let dev = try ledger.saveProject("Dev")

        // Historical session on Dev: [base, base + 600].
        try ledger.select(dev, at: base)
        try ledger.finish(at: base + 600)

        // Start a new Dev session at base + 900.
        try ledger.select(dev, at: base + 900)

        // Shifting 6m (360s) earlier -> base + 540 overlaps [base, base + 600] -> rejected!
        let before = ledger
        XCTAssertThrowsError(try ledger.shiftRunningStart(for: dev, by: 360, at: base + 960))
        XCTAssertEqual(ledger, before)

        // Shifting 5m (300s) earlier -> base + 600 touches exact end without overlap -> allowed!
        try ledger.shiftRunningStart(for: dev, by: 300, at: base + 960)
        XCTAssertEqual(ledger.current?.spans.last?.start, base + 600)
        try ledger.validate(now: base + 960)

        // Pause at base + 1000, resume at base + 1200 -> second span cannot shift before base + 1000.
        try ledger.toggleTimer(dev, at: base + 1000)
        try ledger.toggleTimer(dev, at: base + 1200)
        let beforeSecondShift = ledger
        XCTAssertThrowsError(try ledger.shiftRunningStart(for: dev, by: 300, at: base + 1260))
        XCTAssertEqual(ledger, beforeSecondShift)

        // Shifting 120s earlier to base + 1080 stays after prior span's end (base + 1000).
        try ledger.shiftRunningStart(for: dev, by: 120, at: base + 1260)
        XCTAssertEqual(ledger.current?.spans.last?.start, base + 1080)
        try ledger.validate(now: base + 1260)
    }

    func testShiftRunningStartUpgradesV1ToV2OnCrossProjectOverlap() throws {
        var ledger = Ledger()
        let alpha = try ledger.saveProject("Alpha")
        let beta = try ledger.saveProject("Beta")

        // Completed v1 session on Alpha: [base, base + 600].
        try ledger.select(alpha, at: base)
        try ledger.finish(at: base + 600)

        // Running session on Beta starting at base + 700 (still version 1).
        try ledger.select(beta, at: base + 700)
        XCTAssertEqual(ledger.version, 1)

        // With parallelEnabled == false, cross-project overlap must fail without upgrading version.
        var exclusive = ledger
        exclusive.parallelEnabled = false
        XCTAssertThrowsError(try exclusive.shiftRunningStart(for: beta, by: 300, at: base + 760))
        XCTAssertEqual(exclusive.version, 1)
        XCTAssertEqual(exclusive.current?.spans.last?.start, base + 700)

        // With default parallelEnabled (nil / true), shifting into Alpha's interval upgrades v1 -> v2.
        try ledger.shiftRunningStart(for: beta, by: 300, at: base + 760)
        XCTAssertEqual(ledger.version, 2)
        XCTAssertEqual(ledger.current?.spans.last?.start, base + 400)
        try ledger.validate(now: base + 760)
    }

    @MainActor
    func testFocusStoreShiftRunningStartPersistsToSQLite() throws {
        let db = try Database(url: nil)
        let store = try FocusStore(db)
        var initial = Ledger()
        let dev = try initial.saveProject("Dev")
        try initial.startAlongside(dev, at: base + 1000)
        try store.commit(initial, at: base + 1060, uptime: 60)

        try store.shiftRunningStart(for: dev, by: 600, at: base + 1060)
        XCTAssertEqual(store.ledger.current?.spans.last?.start, base + 400)
        XCTAssertEqual(store.elapsed, 660, accuracy: 0.001)
        XCTAssertEqual(try db.load(), store.ledger)
        try store.ledger.validate(now: base + 1060)
    }

    // MARK: - 2. Add Completed Past Session

    func testAddCompletedSessionValidationOverlapAndV1ToV2Upgrade() throws {
        var ledger = Ledger()
        let dev = try ledger.saveProject("Dev")
        let docs = try ledger.saveProject("Docs")
        let now = base + 3600

        // Valid session creation.
        let created = try ledger.addCompletedSession(
            project: dev,
            start: base + 600,
            end: base + 1800,
            note: "  Deep work  ",
            now: now
        )
        XCTAssertEqual(ledger.history.count, 1)
        XCTAssertEqual(created.project, dev)
        XCTAssertEqual(created.note, "Deep work")
        XCTAssertEqual(created.seconds(at: now), 1200)
        XCTAssertEqual(ledger.version, 1)
        try ledger.validate(now: now)

        // Reject future end, end <= start, and unknown project without mutating ledger.
        let snapshot = ledger
        XCTAssertThrowsError(try ledger.addCompletedSession(project: dev, start: now - 60, end: now + 10, note: "", now: now))
        XCTAssertThrowsError(try ledger.addCompletedSession(project: dev, start: base + 100, end: base + 100, note: "", now: now))
        XCTAssertThrowsError(try ledger.addCompletedSession(project: dev, start: base + 200, end: base + 100, note: "", now: now))
        XCTAssertThrowsError(try ledger.addCompletedSession(project: UUID(), start: base, end: base + 60, note: "", now: now))
        XCTAssertEqual(ledger, snapshot)

        // Reject same-project overlap without mutating ledger.
        XCTAssertThrowsError(try ledger.addCompletedSession(project: dev, start: base + 1200, end: base + 2400, note: "", now: now))
        XCTAssertEqual(ledger, snapshot)

        // Cross-project overlap upgrades v1 -> v2 when parallelEnabled != false.
        let overlapSession = try ledger.addCompletedSession(
            project: docs,
            start: base + 1200,
            end: base + 2400,
            note: "Concurrent review",
            now: now
        )
        XCTAssertEqual(ledger.version, 2)
        XCTAssertEqual(ledger.history.count, 2)
        XCTAssertEqual(overlapSession.project, docs)
        try ledger.validate(now: now)
        XCTAssertEqual(try Backup.parse(Backup.export(ledger)), ledger)
    }

    @MainActor
    func testFocusStoreAddCompletedSessionPersistsAndProtectsOnError() throws {
        let db = try Database(url: nil)
        let store = try FocusStore(db)
        try store.change { _ = try $0.saveProject("Design") }
        let design = try XCTUnwrap(store.ledger.projects.first?.id)
        let now = base + 7200

        let created = try store.addCompletedSession(
            project: design,
            start: now - 1800,
            end: now - 600,
            note: "Wireframes",
            at: now
        )
        XCTAssertEqual(store.ledger.history.count, 1)
        XCTAssertEqual(store.ledger.history.first?.id, created.id)
        XCTAssertEqual(try db.load(), store.ledger)

        // Overlapping session on same project throws and keeps SQLite + store unchanged.
        let before = store.ledger
        XCTAssertThrowsError(
            try store.addCompletedSession(project: design, start: now - 1200, end: now - 300, note: "", at: now)
        )
        XCTAssertEqual(store.ledger, before)
        XCTAssertEqual(try db.load(), before)

        // Unassigned completed session works cleanly too.
        try store.addCompletedSession(project: nil, start: now - 300, end: now, note: "Inbox", at: now)
        XCTAssertEqual(store.ledger.history.count, 2)
        XCTAssertEqual(try db.load(), store.ledger)
    }

    // MARK: - 3. Move Away/Idle Time to Another Project

    @MainActor
    func testMoveIdleTimeTrimsRunningTimerAndCreatesTargetSessionAtomically() throws {
        let suite = "TimePocket.tests.moveIdle.\(UUID().uuidString)"
        let prefs = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }

        let db = try Database(url: nil)
        let store = try FocusStore(db, menuBarDefaults: prefs)
        var currentIdle: TimeInterval = 0
        store.idleSeconds = { currentIdle }

        var initial = Ledger()
        let coding = try initial.saveProject("Coding")
        let meeting = try initial.saveProject("Meeting")
        try initial.startAlongside(coding, at: base)
        try store.commit(initial, at: base, uptime: 100)

        // Work 30m (base..base+1800), walk away for 20m (base+1800..base+3000), return at base+3002.
        currentIdle = 1200
        store.tick(at: base + 3000, uptime: 3100)
        currentIdle = 2
        store.tick(at: base + 3002, uptime: 3102)
        let notice = try XCTUnwrap(store.idleNotice)
        XCTAssertEqual(notice.awaySeconds, 1202, accuracy: 5)

        // Work 5m more before moving the away time to Meeting while keeping Coding running.
        store.tick(at: base + 3302, uptime: 3402)
        try store.moveIdleTime(to: meeting, keepRunning: true)

        XCTAssertNil(store.idleNotice)
        XCTAssertEqual(store.ledger.runningCount, 1)
        XCTAssertEqual(store.ledger.current?.project, coding)
        XCTAssertEqual(store.ledger.current?.spans.count, 2)
        XCTAssertEqual(store.elapsed, 2100, accuracy: 5)

        XCTAssertEqual(store.ledger.history.count, 1)
        let moved = try XCTUnwrap(store.ledger.history.first)
        XCTAssertEqual(moved.project, meeting)
        XCTAssertEqual(moved.spans.first?.start, notice.since)
        XCTAssertEqual(moved.spans.first?.end, notice.returnedAt)
        XCTAssertEqual(moved.seconds(at: base + 3302), 1202, accuracy: 5)
        try store.ledger.validate(now: base + 3302)
        XCTAssertEqual(try db.load(), store.ledger)
    }

    @MainActor
    func testMoveIdleTimeRejectsOverlapOnTargetAtomicallyAndSupportsPauseMode() throws {
        let suite = "TimePocket.tests.moveIdleConflict.\(UUID().uuidString)"
        let prefs = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }

        let db = try Database(url: nil)
        let store = try FocusStore(db, menuBarDefaults: prefs)
        var currentIdle: TimeInterval = 0
        store.idleSeconds = { currentIdle }

        var initial = Ledger()
        let coding = try initial.saveProject("Coding")
        let meeting = try initial.saveProject("Meeting")
        try initial.startAlongside(coding, at: base)
        try initial.addCompletedSession(project: meeting, start: base + 1900, end: base + 2200, note: "Existing", now: base + 2200)
        XCTAssertEqual(initial.version, 2)
        try store.commit(initial, at: base + 2200, uptime: 2200)

        // Trigger away notice covering base+1800..base+3002 (overlaps Meeting's existing session).
        currentIdle = 1200
        store.tick(at: base + 3000, uptime: 3000)
        currentIdle = 1
        store.tick(at: base + 3002, uptime: 3002)
        XCTAssertNotNil(store.idleNotice)

        let before = store.ledger
        XCTAssertThrowsError(try store.moveIdleTime(to: meeting, keepRunning: true))
        // On conflict, nothing is mutated and notice stays visible so the user can choose another target.
        XCTAssertEqual(store.ledger, before)
        XCTAssertEqual(try db.load(), before)
        XCTAssertNotNil(store.idleNotice)

        // Moving to Unassigned with keepRunning: false succeeds, pauses Coding, and records Unassigned session.
        try store.moveIdleTime(to: nil, keepRunning: false)
        XCTAssertNil(store.idleNotice)
        XCTAssertEqual(store.ledger.runningCount, 0)
        XCTAssertEqual(store.ledger.current?.pause, .manual)
        XCTAssertEqual(store.ledger.history.count, 2)
        XCTAssertNil(store.ledger.history.last?.project)
        try store.ledger.validate(now: base + 3002)
        XCTAssertEqual(try db.load(), store.ledger)
    }

    // MARK: - 4. Sleep-Paused Helpers & Short Misclick (<10s) Discard

    @MainActor
    func testSleepPausedResumeAndFinishHelpersPreserveManualPauses() throws {
        let db = try Database(url: nil)
        let store = try FocusStore(db)
        var initial = Ledger()
        let a = try initial.saveProject("Alpha")
        let b = try initial.saveProject("Beta")
        let c = try initial.saveProject("Gamma")

        try initial.startAlongside(a, at: base)
        try initial.startAlongside(b, at: base + 10)
        try initial.startAlongside(c, at: base + 20)
        // Manually pause Gamma before Mac sleeps; Alpha and Beta are running when Mac sleeps.
        try initial.toggleTimer(c, at: base + 30)
        try initial.suspendAll(.sleep, at: base + 60)
        try store.commit(initial, at: base + 60, uptime: 60)

        XCTAssertTrue(store.hasSleepPausedTimers)
        XCTAssertEqual(store.ledger.timer(for: a)?.session?.pause, .sleep)
        XCTAssertEqual(store.ledger.timer(for: b)?.session?.pause, .sleep)
        XCTAssertEqual(store.ledger.timer(for: c)?.session?.pause, .manual)

        // Resume all sleep-paused timers -> Alpha and Beta resume; Gamma stays manually paused.
        try store.resumeSleepPaused(at: base + 300)
        XCTAssertFalse(store.hasSleepPausedTimers)
        XCTAssertEqual(store.ledger.runningCount, 2)
        XCTAssertTrue(store.ledger.timer(for: a)?.running == true)
        XCTAssertTrue(store.ledger.timer(for: b)?.running == true)
        XCTAssertEqual(store.ledger.timer(for: c)?.session?.pause, .manual)
        XCTAssertEqual(try db.load(), store.ledger)

        // Suspend again for sleep, then finish all sleep-paused timers -> Alpha & Beta move to history, Gamma stays paused.
        var sleeping = store.ledger
        try sleeping.suspendAll(.sleep, at: base + 400)
        try store.commit(sleeping, at: base + 400, uptime: 400)
        XCTAssertTrue(store.hasSleepPausedTimers)

        try store.finishSleepPaused(at: base + 500)
        XCTAssertFalse(store.hasSleepPausedTimers)
        XCTAssertEqual(store.ledger.history.count, 2)
        XCTAssertEqual(Set(store.ledger.history.compactMap(\.project)), Set([a, b]))
        XCTAssertEqual(store.ledger.timers.count, 1)
        XCTAssertEqual(store.ledger.current?.project, c)
        XCTAssertEqual(store.ledger.current?.pause, .manual)
        try store.ledger.validate(now: base + 500)
        XCTAssertEqual(try db.load(), store.ledger)
    }

    @MainActor
    func testShortMisclickDiscardRemovesSubTenSecondSessionAndNormalSessionIsNotShort() throws {
        let db = try Database(url: nil)
        let store = try FocusStore(db)
        var initial = Ledger()
        let work = try initial.saveProject("Work")
        try initial.startAlongside(work, at: base)
        try store.commit(initial, at: base, uptime: 0)

        // Finish after 4 seconds (<10s) -> justSavedIsShort == true.
        try store.finish(work, at: base + 4)
        let shortID = try XCTUnwrap(store.justSaved)
        XCTAssertTrue(store.justSavedIsShort)
        XCTAssertEqual(store.ledger.history.count, 1)
        XCTAssertEqual(store.ledger.history.first?.id, shortID)

        // Discard removes accidental micro-session from history and SQLite, and clears justSaved.
        try store.discardJustSaved()
        XCTAssertNil(store.justSaved)
        XCTAssertFalse(store.justSavedIsShort)
        XCTAssertTrue(store.ledger.history.isEmpty)
        XCTAssertEqual(try db.load(), store.ledger)

        // Start again and finish after exactly 10 seconds (>=10s) -> justSavedIsShort == false.
        var next = store.ledger
        try next.startAlongside(work, at: base + 20)
        try store.commit(next, at: base + 20, uptime: 20)
        try store.finish(work, at: base + 30)
        XCTAssertNotNil(store.justSaved)
        XCTAssertFalse(store.justSavedIsShort)
        XCTAssertEqual(store.ledger.history.count, 1)
        XCTAssertEqual(try db.load(), store.ledger)
    }

    func testTrustRecoveryBilingualStrings() {
        let previous = UserDefaults.standard.object(forKey: "TimePocket.interfaceLanguage")
        defer { UserDefaults.standard.set(previous, forKey: "TimePocket.interfaceLanguage") }

        AppLanguage.english.save(to: .standard)
        XCTAssertEqual(L10n.startedEarlier, "Started earlier…")
        XCTAssertEqual(L10n.minutesEarlier(15), "-15m")
        XCTAssertEqual(L10n.addSession, "Add Session")
        XCTAssertEqual(L10n.addSessionMenu, "Add Session…")
        XCTAssertEqual(L10n.moveIdleToProject, "Move to Project…")
        XCTAssertEqual(L10n.sleepPausedBanner, "Paused when your Mac slept")
        XCTAssertEqual(L10n.discard, "Discard")

        AppLanguage.korean.save(to: .standard)
        XCTAssertEqual(L10n.startedEarlier, "시작 시각 앞당기기")
        XCTAssertEqual(L10n.minutesEarlier(15), "-15분")
        XCTAssertEqual(L10n.addSession, "세션 추가")
        XCTAssertEqual(L10n.addSessionMenu, "세션 직접 추가…")
        XCTAssertEqual(L10n.moveIdleToProject, "다른 프로젝트로 기록…")
        XCTAssertEqual(L10n.sleepPausedBanner, "Mac 잠자기로 일시정지됐어요")
        XCTAssertEqual(L10n.discard, "버리기")
    }
}
