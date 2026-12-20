import XCTest
@testable import TimePocket

final class TimePocketTests: XCTestCase {
    let base = Date(timeIntervalSince1970: 1_700_000_000)
    func at(_ n: Double) -> Date { base.addingTimeInterval(n) }

    func testApprovedExample() throws {
        var l = Ledger()
        let a = try l.saveProject("개발"), b = try l.saveProject("회의")
        try l.select(a,at:base)
        try l.select(b,at:at(1800))
        try l.select(a,at:at(3180))
        try l.pause(.manual,at:at(3780))
        try l.select(a,at:at(4080))
        let now = at(4938)
        let totals = Totals(l.sessions,now:now,range:Period.all.range(now))
        XCTAssertEqual(totals.seconds,4638)
        XCTAssertEqual(totals.byProject[a],3258)
        XCTAssertEqual(totals.byProject[b],1380)
        XCTAssertEqual(Clock.full(l.current!.seconds(at:now)),"00:24:18")
        XCTAssertEqual(Clock.full(totals.seconds),"01:17:18")
        try l.validate()
    }

    func testHundredAtomicSwitches() throws {
        var l = Ledger()
        let db = try Database(url:nil)
        let a = try l.saveProject("a"), b = try l.saveProject("b")
        try l.select(a,at:base)
        for i in 1...100 {
            let time = at(Double(i)*1.25)
            let project = i % 2 == 0 ? a : b
            try l.select(project,at:time)
            try l.select(project,at:time)
            XCTAssertEqual(l.history.last?.spans.last?.end,l.current?.spans.first?.start)
            try l.validate()
            try db.save(l)
        }
        XCTAssertEqual(l.history.count,100)
        XCTAssertEqual(try db.load(),l)
        XCTAssertEqual(l.total(at:at(125),in:Period.all.range(base)),125)
    }

    func testRunningAndPausedUndo() throws {
        var l = Ledger()
        let a = try l.saveProject("A")
        try l.select(a,at:base)
        let first = try XCTUnwrap(l.select(nil,at:at(60)))
        try l.undo(first,at:at(69))
        XCTAssertEqual(l.current?.seconds(at:at(69)),69)
        XCTAssertTrue(l.history.isEmpty)
        try l.pause(.manual,at:at(70))
        let second = try XCTUnwrap(l.select(nil,at:at(80)))
        try l.undo(second,at:at(82))
        XCTAssertEqual(l.current?.seconds(at:at(92)),70)
        XCTAssertEqual(l.current?.pause,.manual)
        let third = try XCTUnwrap(l.select(nil,at:at(92)))
        XCTAssertThrowsError(try l.undo(third,at:at(102)))
        XCTAssertEqual(l.history.first?.spans.last?.end,at(70))
    }

    func testSleepAndQuit() throws {
        var l = Ledger()
        try l.select(nil,at:base)
        try l.pause(.sleep,at:at(1200))
        try l.pause(.quit,at:at(1800))
        XCTAssertEqual(l.current?.pause,.sleep)
        XCTAssertEqual(l.current?.seconds(at:at(3600)),1200)
        try l.select(nil,at:at(3900))
        try l.finish(at:at(4500))
        XCTAssertEqual(l.history[0].seconds(at:at(4500)),1800)
        XCTAssertEqual(l.history[0].spans.count,2)
        XCTAssertNil(l.current)
    }

    func testBoundaryAndSpringDST() throws {
        var c = Calendar(identifier:.gregorian)
        c.timeZone = TimeZone(identifier:"America/New_York")!
        let zero = c.date(from:DateComponents(year:2025,month:3,day:9))!
        let range = Period.day.range(zero,calendar:c)
        XCTAssertEqual(range.duration,23*3600)
        let s = Span(start:zero.addingTimeInterval(-600),end:zero.addingTimeInterval(1200))
        XCTAssertEqual(s.seconds(at:zero),1800)
        XCTAssertEqual(s.seconds(at:zero,in:range),1200)
        XCTAssertEqual(c.component(.weekday,from:Period.week.range(zero,calendar:c).start),2)
    }

    func testOrderArchiveAndKeys() throws {
        var l = Ledger()
        let first = try l.saveProject("개발")
        let second = try l.saveProject("회의")
        l.shortcuts[first.uuidString] = Shortcut(code:18,flags:4608,label:"⌃⇧1")
        l.reorder([1],to:0)
        XCTAssertEqual(l.visible.map(\.id),[second,first])
        XCTAssertNotNil(l.shortcuts[first.uuidString])
        try l.select(first,at:base)
        XCTAssertThrowsError(try l.archive(first))
        try l.finish(at:at(20))
        try l.archive(first)
        XCTAssertNil(l.shortcuts[first.uuidString])
        XCTAssertEqual(l.history.first?.project,first)
        XCTAssertThrowsError(try l.saveProject(" 개발 "))
        try l.archive(first)
        XCTAssertEqual(l.visible.last?.id,first)
        try l.validate()
    }

    func testBackupRejectsOverlapAndDamage() throws {
        var l = Ledger()
        try l.select(nil,at:base)
        XCTAssertThrowsError(try Backup.export(l))
        try l.finish(at:at(60))
        let data = try Backup.export(l)
        XCTAssertEqual(try Backup.parse(data),l)
        XCTAssertThrowsError(try Backup.parse(data.prefix(15)))
        l.history.append(Session(project:nil,spans:[Span(start:at(10),end:at(49))]))
        XCTAssertThrowsError(try l.validate(backup:true))
        l.history.removeLast()
        l.version = 5
        XCTAssertThrowsError(try l.validate())
    }

    func testDiskReopenWithPendingSession() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:dir) }
        let url = dir.appendingPathComponent("test.sqlite")
        var l = Ledger()
        let a = try l.saveProject("업무")
        try l.select(a,at:base)
        l.lastSeen = at(60)
        do {
            let db = try Database(url:url)
            try db.save(l)
        }
        let db = try Database(url:url)
        XCTAssertEqual(try db.load(),l)
    }

    func testSQLiteRollback() throws {
        let db = try Database(url:nil)
        var l = Ledger()
        let a = try l.saveProject("개발")
        try l.select(a,at:base)
        try db.save(l)
        var proposal = l
        try proposal.select(nil,at:at(60))
        try db.exec("CREATE TRIGGER simulate_failure BEFORE INSERT ON app_state BEGIN SELECT RAISE(ABORT, 'full'); END;")
        XCTAssertThrowsError(try db.save(proposal))
        XCTAssertEqual(try db.load(),l)
    }

    func testRecoveryChecksAndStaleKeys() async throws {
        try await MainActor.run {
            let db = try Database(url:nil)
            var l = Ledger()
            try l.select(nil,at:base)
            l.lastSeen = at(60)
            try db.save(l)
            let store = try FocusStore(db)
            XCTAssertEqual(store.elapsed,60)
            XCTAssertThrowsError(try store.finish())
            try store.resolve(at(90))
            XCTAssertEqual(store.ledger.history.first?.seconds(at:Date()),90)
            XCTAssertNil(store.recovery)
            store.updateKeys = { _ in throw Problem("conflict") }
            XCTAssertThrowsError(try store.change { $0.shortcuts["panel"] = Shortcut(code:18,flags:4608,label:"⌃⇧1") })
            XCTAssertTrue(store.ledger.shortcuts.isEmpty)
        }
    }
}
