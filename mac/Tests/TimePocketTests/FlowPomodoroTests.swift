import XCTest
@testable import TimePocket

final class FlowPomodoroTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_750_000_000)

    @MainActor
    func testSwitchToFromTwoParallelTimersSetsPendingUndoAndRestoresWithinTenSeconds() throws {
        let db = try Database(url: nil)
        let store = try FocusStore(db)

        var alpha: UUID!
        var beta: UUID!
        var gamma: UUID!
        try store.change {
            alpha = try $0.saveProject("Alpha")
            beta = try $0.saveProject("Beta")
            gamma = try $0.saveProject("Gamma")
        }

        // Start two parallel timers (Alpha at base, Beta at base + 15).
        var initial = store.ledger
        try initial.startAlongside(alpha, at: base)
        try initial.startAlongside(beta, at: base + 15)
        try store.commit(initial, at: base + 15, uptime: 15)
        XCTAssertEqual(store.ledger.runningCount, 2)
        XCTAssertTrue(store.ledger.history.isEmpty)

        // Switch exclusively to Gamma at base + 60 -> finishes both Alpha and Beta and sets 10s undo.
        let switchTime = base + 60
        try store.switchTo(gamma, at: switchTime)
        XCTAssertEqual(store.ledger.runningCount, 1)
        XCTAssertEqual(store.ledger.current?.project, gamma)
        XCTAssertEqual(store.ledger.history.count, 2)
        let undo = try XCTUnwrap(store.pending)
        XCTAssertEqual(undo.finishedCount, 2)
        XCTAssertEqual(undo.date, switchTime)
        XCTAssertEqual(try db.load(), store.ledger)

        // Undo within 10s (at +5s) restores both running timers and removes them from history.
        try store.undo(at: switchTime + 5)
        XCTAssertNil(store.pending)
        XCTAssertEqual(store.ledger.runningCount, 2)
        XCTAssertNotNil(store.ledger.timer(for: alpha))
        XCTAssertNotNil(store.ledger.timer(for: beta))
        XCTAssertNil(store.ledger.timer(for: gamma))
        XCTAssertTrue(store.ledger.history.isEmpty)
        XCTAssertEqual(store.ledger.timer(for: alpha)?.session?.seconds(at: switchTime + 5), 65)
        XCTAssertEqual(store.ledger.timer(for: beta)?.session?.seconds(at: switchTime + 5), 50)
        try store.ledger.validate()
        XCTAssertEqual(try db.load(), store.ledger)

        // Switch again at base + 80; attempting undo at >= 10s throws undoExpired without mutating state.
        let secondSwitch = base + 80
        try store.switchTo(gamma, at: secondSwitch)
        let afterSecondSwitch = store.ledger
        XCTAssertNotNil(store.pending)
        XCTAssertThrowsError(try store.undo(at: secondSwitch + 10)) { error in
            XCTAssertEqual(error.localizedDescription, L10n.undoExpired)
        }
        XCTAssertEqual(store.ledger, afterSecondSwitch)
        XCTAssertEqual(try db.load(), afterSecondSwitch)
    }

    @MainActor
    func testSwitchToUndoAcrossPomodoroDeadlineClosesDueTimerCleanly() throws {
        let db = try Database(url: nil)
        let store = try FocusStore(db)

        var alpha: UUID!
        var beta: UUID!
        var gamma: UUID!
        try store.change {
            $0.plan = Pomodoro(enabled: true, focusMinutes: 1, shortMinutes: 5, longMinutes: 15, rounds: 4)
            alpha = try $0.saveProject("Alpha")
            beta = try $0.saveProject("Beta")
            gamma = try $0.saveProject("Gamma")
        }

        var initial = store.ledger
        try initial.startAlongside(alpha, at: base)
        try initial.startAlongside(beta, at: base + 20)
        try store.commit(initial, at: base + 20, uptime: 20)

        // Switch at +58s (2s before Alpha's 60s Pomodoro deadline), then undo at +63s (5s later).
        try store.switchTo(gamma, at: base + 58)
        try store.undo(at: base + 63)

        // Alpha completes at its exact 60s deadline and enters break; Beta keeps running.
        XCTAssertEqual(store.ledger.runningCount, 1)
        XCTAssertEqual(store.ledger.timer(for: beta)?.running, true)
        XCTAssertEqual(store.ledger.timer(for: alpha)?.rest?.end, base + 360)
        XCTAssertEqual(store.ledger.history.count, 1)
        XCTAssertEqual(store.ledger.history.first?.project, alpha)
        XCTAssertEqual(store.ledger.history.first?.seconds(at: base + 63), 60)
        try store.ledger.validate()
    }

    @MainActor
    func testExtendPomodoroAddsFiveMinutesPersistsInSQLiteAndResetsNextRound() throws {
        let db = try Database(url: nil)
        let store = try FocusStore(db)

        var alpha: UUID!
        var beta: UUID!
        try store.change {
            $0.plan = Pomodoro(enabled: true, focusMinutes: 50, shortMinutes: 10, longMinutes: 15, rounds: 4)
            alpha = try $0.saveProject("Alpha")
            beta = try $0.saveProject("Beta")
        }

        var running = store.ledger
        try running.startAlongside(alpha, at: base)
        try store.commit(running, at: base, uptime: 0)
        XCTAssertEqual(store.ledger.focusEnd, base + 3000)
        XCTAssertEqual(store.countdown, "50:00")

        // Extend Alpha by +5m (300s) -> deadline moves to +3300s and countdown becomes 55:00.
        try store.extendPomodoro(for: alpha)
        XCTAssertEqual(store.ledger.plan.extraSeconds, 300)
        XCTAssertEqual(store.ledger.focusEnd, base + 3300)
        XCTAssertEqual(store.countdown, "55:00")
        XCTAssertEqual(store.ledger.version, 1)

        // Persist across SQLite save/load cleanly.
        let reloaded = try db.load()
        XCTAssertEqual(reloaded, store.ledger)
        XCTAssertEqual(reloaded.plan.extraSeconds, 300)
        XCTAssertEqual(reloaded.focusEnd, base + 3300)

        // Passing the original 50m mark keeps running with 04:55 left.
        store.tick(at: base + 3005, uptime: 3005)
        XCTAssertEqual(store.ledger.runningCount, 1)
        XCTAssertNil(store.ledger.plan.rest)
        XCTAssertEqual(store.countdown, "04:55")

        // Passing the extended 55m mark completes the round at +3300s and clears extraSeconds.
        store.tick(at: base + 3302, uptime: 3302)
        XCTAssertEqual(store.ledger.runningCount, 0)
        XCTAssertNotNil(store.ledger.plan.rest)
        XCTAssertNil(store.ledger.plan.extraSeconds)
        XCTAssertEqual(store.ledger.history.last?.seconds(at: base + 3302), 3300)
        try store.ledger.validate()

        // Starting the next round resets back to the base 50m duration.
        var nextRound = store.ledger
        try nextRound.startAlongside(alpha, at: base + 3310)
        try store.commit(nextRound, at: base + 3310, uptime: 3310)
        XCTAssertNil(store.ledger.plan.extraSeconds)
        XCTAssertEqual(store.ledger.focusEnd, base + 6310)
        XCTAssertEqual(store.countdown, "50:00")

        // Parallel timers keep independent extensions across SQLite save/load.
        var parallelState = store.ledger
        try parallelState.startAlongside(beta, at: base + 3320)
        try store.commit(parallelState, at: base + 3320, uptime: 3320)
        try store.extendPomodoro(for: alpha, by: 300)
        XCTAssertEqual(store.ledger.timer(for: alpha)?.extraSeconds, 300)
        XCTAssertNil(store.ledger.timer(for: beta)?.extraSeconds)
        XCTAssertEqual(store.ledger.timer(for: alpha)?.deadline(plan: store.ledger.plan), base + 6610)
        XCTAssertEqual(store.ledger.timer(for: beta)?.deadline(plan: store.ledger.plan), base + 6320)
        XCTAssertEqual(try db.load(), store.ledger)
        try store.ledger.validate()
    }

    @MainActor
    func testAbsorbBreakIntoFocusRecoversElapsedBreakTimeAndPassesValidation() throws {
        let db = try Database(url: nil)
        let store = try FocusStore(db)

        var alpha: UUID!
        var beta: UUID!
        try store.change {
            $0.plan = Pomodoro(enabled: true, focusMinutes: 50, shortMinutes: 10, longMinutes: 15, rounds: 4)
            alpha = try $0.saveProject("Alpha")
            beta = try $0.saveProject("Beta")
        }

        // Round 1 starts at base and completes at base + 3000 -> short break starts (completed = 1).
        var initial = store.ledger
        try initial.startAlongside(alpha, at: base)
        try store.commit(initial, at: base, uptime: 0)
        store.tick(at: base + 3001, uptime: 3001)
        XCTAssertNil(store.ledger.current)
        XCTAssertEqual(store.ledger.history.count, 1)
        XCTAssertEqual(store.ledger.plan.completed, 1)
        XCTAssertEqual(store.ledger.plan.rest?.isLong, false)

        // User kept working 7 minutes past the bell (base + 3420) without noticing -> absorb break into focus.
        store.tick(at: base + 3420, uptime: 3420)
        try store.absorbBreakIntoFocus(for: alpha)
        XCTAssertNil(store.ledger.plan.rest)
        XCTAssertEqual(store.ledger.plan.completed, 0)
        XCTAssertTrue(store.ledger.history.isEmpty)
        XCTAssertEqual(store.ledger.current?.project, alpha)
        XCTAssertEqual(store.ledger.current?.running, true)
        XCTAssertEqual(store.elapsed, 3420, accuracy: 0.001)
        XCTAssertEqual(store.countdown, "05:00")
        XCTAssertEqual(store.ledger.focusEnd, base + 3720)
        try store.ledger.validate()
        XCTAssertEqual(try db.load(), store.ledger)

        // Subsequent tick keeps running and does NOT immediately re-fire the bell.
        store.tick(at: base + 3430, uptime: 3430)
        XCTAssertEqual(store.ledger.runningCount, 1)
        XCTAssertNil(store.ledger.plan.rest)
        XCTAssertEqual(store.elapsed, 3430, accuracy: 0.001)
        XCTAssertEqual(store.countdown, "04:50")

        // Round 4 -> long break (completed wraps to 0, isLong == true), user misses break completely (+20m).
        var round4 = Ledger()
        round4.plan = Pomodoro(enabled: true, focusMinutes: 50, shortMinutes: 10, longMinutes: 15, rounds: 4)
        let project = try round4.saveProject("Deep Work")
        try round4.startAlongside(project, at: base)
        round4.plan.completed = 3
        try round4.advanceTimers(at: base + 3001)
        XCTAssertEqual(round4.plan.completed, 0)
        XCTAssertEqual(round4.plan.rest?.isLong, true)

        let lateReturn = base + 4200 // 20 minutes after bell, 5 minutes past end of 15m long break.
        XCTAssertTrue(try round4.absorbBreakIntoFocus(for: project, at: lateReturn))
        XCTAssertNil(round4.plan.rest)
        XCTAssertEqual(round4.plan.completed, 3)
        XCTAssertTrue(round4.history.isEmpty)
        XCTAssertEqual(round4.current?.seconds(at: lateReturn), 4200)
        XCTAssertEqual(round4.focusEnd, lateReturn + 300)
        try round4.validate()

        // Parallel mode: absorbing a resting timer keeps the other running timer active and valid.
        var parallel = Ledger()
        parallel.plan = Pomodoro(enabled: true, focusMinutes: 1, shortMinutes: 2, longMinutes: 5, rounds: 2)
        let pA = try parallel.saveProject("A")
        let pB = try parallel.saveProject("B")
        try parallel.startAlongside(pA, at: base)
        try parallel.startAlongside(pB, at: base + 30)
        try parallel.advanceTimers(at: base + 62) // A enters break, B still running.
        XCTAssertNotNil(parallel.timer(for: pA)?.rest)
        XCTAssertEqual(parallel.timer(for: pB)?.running, true)

        XCTAssertTrue(try parallel.absorbBreakIntoFocus(for: pA, at: base + 75))
        XCTAssertEqual(parallel.runningCount, 2)
        XCTAssertEqual(parallel.timer(for: pA)?.session?.seconds(at: base + 75), 75)
        XCTAssertEqual(parallel.timer(for: pB)?.session?.seconds(at: base + 75), 45)
        try parallel.validate()

        // Keep compiler happy with beta variable used to assert multi-project setup.
        XCTAssertNotEqual(alpha, beta)
    }

    func testLegacyBackupCompatibilityAndBilingualLabels() throws {
        let legacyJSON = Data(#"{"version":1,"projects":[],"history":[],"showName":false,"shortcuts":{},"pomodoro":{"enabled":true,"focusMinutes":50,"shortMinutes":10,"longMinutes":15,"rounds":4,"sound":true,"completed":0,"defaultsRevision":2}}"#.utf8)
        let parsed = try Backup.parse(legacyJSON)
        XCTAssertNil(parsed.plan.extraSeconds)
        XCTAssertEqual(parsed.version, 1)

        let exported = try Backup.export(parsed)
        XCTAssertFalse(String(decoding: exported, as: UTF8.self).contains("extraSeconds"))

        let pid = UUID()
        let enFocus = PomodoroNotifier.alertCopy(
            for: .focusCompleted(project: pid, isLongBreak: false, breakMinutes: 10),
            projectName: "Design",
            language: .english
        )
        let koFocus = PomodoroNotifier.alertCopy(
            for: .focusCompleted(project: pid, isLongBreak: false, breakMinutes: 10),
            projectName: "디자인",
            language: .korean
        )
        let enBreak = PomodoroNotifier.alertCopy(for: .breakCompleted(project: pid), projectName: "Design", language: .english)
        let koBreak = PomodoroNotifier.alertCopy(for: .breakCompleted(project: pid), projectName: "디자인", language: .korean)

        XCTAssertEqual(enFocus.secondaryActionTitle, "+5 min")
        XCTAssertEqual(koFocus.secondaryActionTitle, "5분 연장")
        XCTAssertEqual(enBreak.secondaryActionTitle, "Count Break as Focus & Continue")
        XCTAssertEqual(koBreak.secondaryActionTitle, "휴식 시간도 몰입에 합산")
    }
}
