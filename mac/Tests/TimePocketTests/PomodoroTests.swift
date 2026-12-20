import XCTest
@testable import TimePocket

final class PomodoroTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    func testLegacyDataUsesStopwatchUntilEnabled() throws {
        let old = Data(#"{"version":1,"projects":[],"history":[],"showName":false,"shortcuts":{}}"#.utf8)
        var l = try Backup.parse(old)
        XCTAssertNil(l.pomodoro)
        XCTAssertFalse(l.plan.enabled)
        try l.select(nil, at:start)
        XCTAssertNil(l.focusEnd)
        XCTAssertFalse(try l.completeIfDue(at:start + 3600))
        try l.finish(at:start + 3600)
        XCTAssertEqual(l.history.first?.seconds(at:start),3600)
        l.plan.enabled = true
        l.plan.focusMinutes = 35
        l.plan.sound = false
        XCTAssertEqual(try Backup.parse(Backup.export(l)),l)
        l.plan.rounds = 0
        XCTAssertThrowsError(try Backup.export(l))
        l.plan.rounds = 4
        l.plan.focusMinutes = Int.max
        XCTAssertThrowsError(try Backup.parse(JSONEncoder().encode(l)))
    }

    func testDefaultFourRoundsAndLateTicksExcludeRest() throws {
        var l = Ledger()
        l.plan.enabled = true
        let project = try l.saveProject("Design")
        var stamp = start
        for round in 1...4 {
            try l.select(project,at:stamp)
            XCTAssertEqual(l.plan.roundLabel,"\(round)/4")
            XCTAssertNil(l.plan.rest)
            let end = stamp + 1500
            XCTAssertEqual(l.focusEnd,end)
            XCTAssertFalse(try l.completeIfDue(at:end - 0.001))
            XCTAssertTrue(try l.completeIfDue(at:end + 2.8))
            XCTAssertNil(l.current)
            let rest = try XCTUnwrap(l.plan.rest)
            XCTAssertEqual(rest.project,project)
            XCTAssertEqual(rest.isLong,round == 4)
            XCTAssertEqual(l.history.last?.spans.last?.end,end)
            XCTAssertEqual(rest.end,end + (round == 4 ? 900 : 300))
            XCTAssertFalse(try l.completeIfDue(at:rest.end + 400))
            XCTAssertNil(l.current)
            try l.validate()
            stamp = rest.end + 400
        }
        XCTAssertEqual(l.history.count,4)
        XCTAssertEqual(l.total(at:stamp,in:DateInterval(start:start,end:stamp)),6000)
        XCTAssertEqual(l.plan.completed,0)
        try l.select(project,at:stamp)
        XCTAssertEqual(l.plan.roundLabel,"1/4")
    }

    func testPausesSleepAndQuitStopTheFocusClock() throws {
        var l = Ledger()
        l.plan.enabled = true
        l.plan.focusMinutes = 1
        try l.select(nil,at:start)
        var stamp = start
        for reason in [Pause.manual, .sleep, .quit] {
            try l.pause(reason,at:stamp + 10)
            XCTAssertNil(l.focusEnd)
            XCTAssertFalse(try l.completeIfDue(at:stamp + 1200))
            stamp = stamp + 1210
            try l.select(nil,at:stamp)
        }
        XCTAssertEqual(l.focusEnd, stamp + 30)
        try l.pause(.manual,at:stamp + 31)
        XCTAssertEqual(l.history.first?.seconds(at:stamp + 31),60)
        XCTAssertEqual(l.plan.rest?.end,stamp + 330)
        XCTAssertEqual(l.plan.completed,1)
        try l.validate()
    }

    func testSkipRestSwitchAndFinishEarly() throws {
        var l = Ledger()
        l.plan = Pomodoro(enabled:true,focusMinutes:1,shortMinutes:2,longMinutes:8,rounds:2)
        let project = try l.saveProject("A")
        try l.select(nil,at:start)
        try l.completeIfDue(at:start + 60)
        XCTAssertEqual(l.plan.rest?.end,start + 180)
        try l.select(project,at:start + 65)
        XCTAssertNil(l.plan.rest)
        XCTAssertEqual(l.plan.roundLabel,"2/2")
        try l.select(nil,at:start + 75)
        XCTAssertEqual(l.history.last?.seconds(at:start + 75),10)
        XCTAssertEqual(l.plan.completed,1)
        XCTAssertEqual(l.focusEnd,start + 135)
        try l.finish(at:start + 136)
        XCTAssertEqual(l.plan.rest?.end,start + 615)
        try l.finish(at:start + 145)
        XCTAssertFalse(l.timerInUse)
        XCTAssertTrue(l.plan.enabled)
        try l.select(project,at:start + 150)
        try l.finish(at:start + 155)
        XCTAssertEqual(l.history.last?.seconds(at:start + 155),5)
        XCTAssertNil(l.plan.rest)
        XCTAssertEqual(l.plan.completed,0)
        try l.validate()
    }

    func testUndoAcrossDeadlineCannotOvercount() throws {
        var l = Ledger()
        l.plan.enabled = true
        let project = try l.saveProject("A")
        try l.select(nil,at:start)
        let undo = try XCTUnwrap(l.select(project,at:start + 1498))
        try l.undo(undo,at:start + 1503)
        XCTAssertEqual(l.history.count,1)
        XCTAssertEqual(l.history.first?.spans.last?.end,start + 1500)
        XCTAssertEqual(l.plan.rest?.end,start + 1800)
        XCTAssertNil(l.current)
        try l.validate()
    }

    func testPersistRestAndRejectUnfinishedBackup() throws {
        var l = Ledger()
        let db = try Database(url:nil)
        l.plan.enabled = true
        let project = try l.saveProject("Writing")
        try l.select(project,at:start)
        try l.completeIfDue(at:start + 1500)
        try db.save(l)
        XCTAssertEqual(try db.load(),l)
        XCTAssertThrowsError(try Backup.export(l))
        XCTAssertThrowsError(try l.archive(project))
        try l.finish(at:start + 1550)
        try l.archive(project)
        XCTAssertEqual(try Backup.parse(Backup.export(l)),l)
    }

    func testStoreTicksPlayOneChimePerTransitionAndWaitForClick() async throws {
        try await MainActor.run {
            let db = try Database(url:nil)
            let store = try FocusStore(db)
            var bells = 0
            store.playChime = { bells += 1 }
            var l = Ledger()
            l.plan.enabled = true
            try l.select(nil,at:self.start)
            try store.commit(l,at:self.start,uptime:0)
            XCTAssertEqual(store.countdown,"25:00")
            store.tick(at:self.start + 1499.4,uptime:1499.4)
            XCTAssertEqual(store.countdown,"00:01")
            store.tick(at:self.start + 1501.3,uptime:1501.3)
            XCTAssertEqual(store.countdown,"04:59")
            XCTAssertEqual(bells,1)
            XCTAssertFalse(store.ready)
            store.tick(at:self.start + 1800,uptime:1800)
            store.tick(at:self.start + 1900,uptime:1900)
            XCTAssertTrue(store.ready)
            XCTAssertEqual(bells,2)
            XCTAssertNil(store.ledger.current)
            XCTAssertEqual(try db.load().history.first?.seconds(at:store.now),1500)
            let reopened = try FocusStore(db)
            XCTAssertTrue(reopened.ready)
            XCTAssertNil(reopened.recovery)
            try reopened.finish()
            XCTAssertFalse(reopened.ledger.timerInUse)
            XCTAssertNil(reopened.countdown)
        }
    }

    func testFailedAutoSaveDoesNotChimeOrDuplicateTime() async throws {
        try await MainActor.run {
            let db = try Database(url:nil)
            let store = try FocusStore(db)
            var l = Ledger()
            l.plan.enabled = true
            try l.select(nil,at:self.start)
            try store.commit(l,at:self.start,uptime:0)
            var bells = 0
            store.playChime = { bells += 1 }
            try db.exec("CREATE TRIGGER fail BEFORE INSERT ON sessions BEGIN SELECT RAISE(ABORT, 'no space'); END;")
            store.tick(at:self.start + 1504,uptime:1504)
            XCTAssertEqual(store.recovery,self.start + 1500)
            XCTAssertEqual(store.elapsed,1500)
            XCTAssertEqual(try db.load(),l)
            XCTAssertEqual(bells,0)
            try db.exec("DROP TRIGGER fail")
            try store.resolve(self.start + 1504)
            XCTAssertEqual(try db.load().history.first?.seconds(at:store.now),1500)
            XCTAssertNil(store.recovery)
            XCTAssertEqual(bells,1)
        }
    }

    func testCountdownRoundingAndHourBoundary() {
        XCTAssertEqual(Clock.countdown(0.05),"00:01")
        XCTAssertEqual(Clock.countdown(-0.9),"00:00")
        XCTAssertEqual(Clock.countdown(3599),"59:59")
        XCTAssertEqual(Clock.countdown(3599.7),"01:00:00")
        XCTAssertEqual(Clock.countdown(7200),"02:00:00")
    }
}
