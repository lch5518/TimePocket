import XCTest
@testable import TimePocket

final class MenuBarTimeModeTests: XCTestCase {
    func testTodayTotalSurvivesFinishRestartProjectSwitchAndPause() async throws {
        try await MainActor.run {
            let suite = "TimePocket.tests.\(UUID().uuidString)"
            let prefs = try XCTUnwrap(UserDefaults(suiteName:suite))
            defer { prefs.removePersistentDomain(forName:suite) }
            let db = try Database(url:nil)
            let store = try FocusStore(db,menuBarDefaults:prefs)
            let start = Calendar.current.startOfDay(for:Date()).addingTimeInterval(8*3600)
            var l = Ledger()
            let a = try l.saveProject("A")
            let b = try l.saveProject("B")
            try l.select(a,at:start)
            try l.finish(at:start + 1200)
            try store.commit(l,at:start + 1200,uptime:0)
            XCTAssertEqual(store.menuBarTimeMode,.todayTotal)
            XCTAssertEqual(store.menuBarTime,"00:20:00")
            XCTAssertEqual(store.menuBarShowsTime,!store.iconOnly)
            try l.select(b,at:start + 1500)
            try store.commit(l,at:start + 1500,uptime:300)
            store.tick(at:start + 1800,uptime:600)
            XCTAssertEqual(store.menuBarTime,"00:25:00")
            try l.pause(.manual,at:start + 1800)
            try store.commit(l,at:start + 1800,uptime:600)
            store.tick(at:start + 2100,uptime:900)
            XCTAssertEqual(store.menuBarTime,"00:25:00")
            XCTAssertEqual(store.menuBarShowsTime,!store.iconOnly)
            try l.select(a,at:start + 2100)
            try store.commit(l,at:start + 2100,uptime:900)
            store.tick(at:start + 2400,uptime:1200)
            XCTAssertEqual(store.menuBarTime,"00:30:00")
            let previous = store.ledger
            store.menuBarTimeMode = .currentTimer
            XCTAssertEqual(store.menuBarTime,"00:05:00")
            XCTAssertEqual(store.ledger,previous)
            XCTAssertEqual(MenuBarTimeMode.read(from:prefs),.currentTimer)
            try l.finish(at:start + 2400)
            try store.commit(l,at:start + 2400,uptime:1200)
            XCTAssertEqual(store.menuBarTime,"")
            XCTAssertFalse(store.menuBarShowsTime)
            let reopened = try FocusStore(db,menuBarDefaults:prefs)
            XCTAssertEqual(reopened.menuBarTimeMode,.currentTimer)
            reopened.menuBarTimeMode = .todayTotal
            reopened.tick(at:start + 2700,uptime:1500)
            XCTAssertEqual(reopened.menuBarTime,"00:30:00")
        }
    }

    func testPomodoroBreakAndMidnightDoNotAddFocusTime() async throws {
        try await MainActor.run {
            let suite = "TimePocket.tests.\(UUID().uuidString)"
            let prefs = try XCTUnwrap(UserDefaults(suiteName:suite))
            defer { prefs.removePersistentDomain(forName:suite) }
            let store = try FocusStore(Database(url:nil),menuBarDefaults:prefs)
            let midnight = Calendar.current.startOfDay(for:Date())
            let start = midnight - 2400
            var l = Ledger()
            l.plan.enabled = true
            try l.select(nil,at:start)
            try store.commit(l,at:start,uptime:0)
            store.tick(at:midnight - 60,uptime:2340)
            XCTAssertEqual(store.menuBarTime,"00:39:00")
            store.tick(at:midnight + 120,uptime:2520)
            XCTAssertEqual(store.menuBarTime,"00:02:00")
            XCTAssertEqual(store.menuBarCurrentTime,"08:00")
            store.tick(at:midnight + 600,uptime:3000)
            XCTAssertEqual(store.menuBarTime,"00:10:00")
            XCTAssertEqual(store.menuBarCurrentTime,"10:00")
            store.tick(at:midnight + 900,uptime:3300)
            XCTAssertEqual(store.menuBarTime,"00:10:00")
            store.menuBarTimeMode = .currentTimer
            XCTAssertEqual(store.menuBarTime,"05:00")
            store.tick(at:midnight + 1200,uptime:3600)
            XCTAssertEqual(store.menuBarTime,L10n.ready)
            store.menuBarTimeMode = .todayTotal
            XCTAssertEqual(store.menuBarTime,"00:10:00")
        }
    }
}
