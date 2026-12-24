import XCTest
@testable import TimePocket

final class PomodoroTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    func testOldDefaultsUpgradeOnceWithoutOverwritingCustomDurations() async throws {
        try await MainActor.run {
            let old = Data(#"{"version":1,"projects":[],"history":[],"showName":false,"shortcuts":{},"pomodoro":{"enabled":true,"focusMinutes":25,"shortMinutes":5,"longMinutes":20,"rounds":3,"sound":false,"completed":0}}"#.utf8)
            let db = try Database(url:nil)
            let legacy = try Backup.parse(old)
            XCTAssertNil(legacy.plan.defaultsRevision)
            try db.save(legacy)
            let store = try FocusStore(db)
            XCTAssertEqual(store.ledger.plan.focusMinutes,50)
            XCTAssertEqual(store.ledger.plan.shortMinutes,10)
            XCTAssertEqual(store.ledger.plan.longMinutes,20)
            XCTAssertEqual(store.ledger.plan.rounds,3)
            XCTAssertFalse(store.ledger.plan.sound)
            XCTAssertTrue(store.ledger.plan.enabled)
            try store.change { $0.plan.focusMinutes = 25; $0.plan.shortMinutes = 5 }
            XCTAssertEqual(try FocusStore(db).ledger,store.ledger)
            var custom = legacy
            custom.plan.focusMinutes = 40
            try db.save(custom)
            XCTAssertEqual(try FocusStore(db).ledger.plan.focusMinutes,40)
            XCTAssertEqual(try FocusStore(db).ledger.plan.shortMinutes,5)
        }
    }

    func testOldActiveCycleKeepsDurationsUntilFinished() async throws {
        try await MainActor.run {
            let db = try Database(url:nil)
            var legacy = Ledger()
            legacy.plan = Pomodoro(enabled:true,focusMinutes:25,shortMinutes:5,defaultsRevision:nil)
            try legacy.select(nil,at:self.start)
            try legacy.pause(.manual,at:self.start + 600)
            try db.save(legacy)
            let store = try FocusStore(db)
            XCTAssertEqual(store.ledger,legacy)
            XCTAssertEqual(store.countdown,"15:00")
            try store.finish()
            XCTAssertEqual(store.ledger.plan.focusMinutes,50)
            XCTAssertEqual(store.ledger.plan.shortMinutes,10)
            XCTAssertEqual(store.ledger.history.first?.seconds(at:store.now),600)
            XCTAssertEqual(try db.load(),store.ledger)
        }
    }

    func testLegacyDataUsesStopwatchUntilEnabled() throws {
        let old = Data(#"{"version":1,"projects":[],"history":[],"showName":false,"shortcuts":{}}"#.utf8)
        var l = try Backup.parse(old)
        XCTAssertNil(l.pomodoro)
        XCTAssertFalse(l.plan.enabled)
        XCTAssertEqual(l.plan.focusMinutes,50)
        XCTAssertEqual(l.plan.shortMinutes,10)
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
            let end = stamp + 3000
            XCTAssertEqual(l.focusEnd,end)
            XCTAssertFalse(try l.completeIfDue(at:end - 0.001))
            XCTAssertTrue(try l.completeIfDue(at:end + 2.8))
            XCTAssertNil(l.current)
            let rest = try XCTUnwrap(l.plan.rest)
            XCTAssertEqual(rest.project,project)
            XCTAssertEqual(rest.isLong,round == 4)
            XCTAssertEqual(l.history.last?.spans.last?.end,end)
            XCTAssertEqual(rest.end,end + (round == 4 ? 900 : 600))
            XCTAssertFalse(try l.completeIfDue(at:rest.end + 400))
            XCTAssertNil(l.current)
            try l.validate()
            stamp = rest.end + 400
        }
        XCTAssertEqual(l.history.count,4)
        XCTAssertEqual(l.total(at:stamp,in:DateInterval(start:start,end:stamp)),12000)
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
        XCTAssertEqual(l.plan.rest?.end,stamp + 630)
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
        let undo = try XCTUnwrap(l.select(project,at:start + 2998))
        try l.undo(undo,at:start + 3003)
        XCTAssertEqual(l.history.count,1)
        XCTAssertEqual(l.history.first?.spans.last?.end,start + 3000)
        XCTAssertEqual(l.plan.rest?.end,start + 3600)
        XCTAssertNil(l.current)
        try l.validate()
    }

    func testPersistRestAndRejectUnfinishedBackup() throws {
        var l = Ledger()
        let db = try Database(url:nil)
        l.plan.enabled = true
        let project = try l.saveProject("Writing")
        try l.select(project,at:start)
        try l.completeIfDue(at:start + 3000)
        try db.save(l)
        XCTAssertEqual(try db.load(),l)
        XCTAssertThrowsError(try Backup.export(l))
        XCTAssertThrowsError(try l.archive(project))
        try l.finish(at:start + 3050)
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
            XCTAssertEqual(store.countdown,"50:00")
            store.tick(at:self.start + 2999.4,uptime:2999.4)
            XCTAssertEqual(store.countdown,"00:01")
            store.tick(at:self.start + 3001.3,uptime:3001.3)
            XCTAssertEqual(store.countdown,"09:59")
            XCTAssertEqual(bells,1)
            XCTAssertFalse(store.ready)
            store.tick(at:self.start + 3600,uptime:3600)
            store.tick(at:self.start + 3700,uptime:3700)
            XCTAssertTrue(store.ready)
            XCTAssertEqual(bells,2)
            XCTAssertNil(store.ledger.current)
            XCTAssertEqual(try db.load().history.first?.seconds(at:store.now),3000)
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
            store.tick(at:self.start + 3004,uptime:3004)
            XCTAssertEqual(store.recovery,self.start + 3000)
            XCTAssertEqual(store.elapsed,3000)
            XCTAssertEqual(try db.load(),l)
            XCTAssertEqual(bells,0)
            try db.exec("DROP TRIGGER fail")
            try store.resolve(self.start + 3004)
            XCTAssertEqual(try db.load().history.first?.seconds(at:store.now),3000)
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

    @MainActor
    func testPomodoroTransitionsEmitDistinctSoundsAndNotificationEvents() throws {
        let db = try Database(url: nil)
        let store = try FocusStore(db)
        var focusBells = 0
        var breakBells = 0
        var permissionRequests = 0
        var receivedEvents: [PomodoroEvent] = []

        store.playChime = { focusBells += 1 }
        store.playBreakChime = { breakBells += 1 }
        store.requestNotifications = { permissionRequests += 1 }
        store.onPomodoroEvents = { receivedEvents.append(contentsOf: $0) }

        var pid: UUID!
        try store.change {
            pid = try $0.saveProject("Map Studio")
            $0.plan.enabled = true
        }
        XCTAssertEqual(permissionRequests, 1)

        var running = store.ledger
        try running.startAlongside(pid, at: start)
        try store.commit(running, at: start, uptime: 0)

        // End of 50m focus round -> focus chime + focusCompleted event
        store.tick(at: start + 3001, uptime: 3001)
        XCTAssertEqual(focusBells, 1)
        XCTAssertEqual(breakBells, 0)
        XCTAssertEqual(receivedEvents, [.focusCompleted(project: pid, isLongBreak: false, breakMinutes: 10)])

        // End of 10m break -> distinct break chime + breakCompleted event
        store.tick(at: start + 3601, uptime: 3601)
        XCTAssertEqual(focusBells, 1)
        XCTAssertEqual(breakBells, 1)
        XCTAssertEqual(receivedEvents.last, .breakCompleted(project: pid))

        let enCopy = PomodoroNotifier.alertCopy(
            for: .focusCompleted(project: pid, isLongBreak: false, breakMinutes: 10),
            projectName: "Map Studio",
            language: .english
        )
        let koCopy = PomodoroNotifier.alertCopy(
            for: .breakCompleted(project: nil),
            projectName: "미분류",
            language: .korean
        )
        XCTAssertTrue(enCopy.title.contains("Map Studio"))
        XCTAssertEqual(PomodoroNotifier.decodeProjectToken(enCopy.projectToken), pid)
        XCTAssertTrue(koCopy.title.contains("휴식 끝"))
        XCTAssertNil(PomodoroNotifier.decodeProjectToken(koCopy.projectToken))
    }
}
