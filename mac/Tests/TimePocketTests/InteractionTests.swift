import AppKit
import SwiftUI
import XCTest
@testable import TimePocket

final class InteractionTests: XCTestCase {
    func testRowDropCoordinatesAndTimerIsolation() throws {
        var l = Ledger()
        for i in 0..<20 { try l.saveProject("프로젝트 \(i)") }
        let selected = l.visible[0].id
        try l.select(selected,at:Date())
        let original = l.current
        for i in 0..<10 {
            let a = i.isMultiple(of:2) ? 19 : 0
            let b = i.isMultiple(of:2) ? 0 : 19
            let moved = l.visible[a]
            let offset = try XCTUnwrap(RowDrop.offset(from:a,to:CGPoint(x:120,y:b*40+18),count:20))
            l.reorder(IndexSet(integer:a),to:offset)
            XCTAssertEqual(l.visible[b],moved)
            XCTAssertEqual(l.current,original)
            XCTAssertTrue(l.history.isEmpty)
        }
        for point in [CGPoint(x:-1,y:70), CGPoint(x:316,y:40), CGPoint(x:200,y:-1), CGPoint(x:2,y:800), CGPoint(x:3,y:0)] {
            XCTAssertNil(RowDrop.offset(from:0,to:point,count:20))
        }
    }

    func testReassignmentPreservesTime() async throws {
        try await MainActor.run {
            let db = try Database(url:nil)
            var l = Ledger()
            let a = try l.saveProject("개발")
            let b = try l.saveProject("문서")
            let now = Date()
            try l.select(a,at:now.addingTimeInterval(-150))
            try l.finish(at:now.addingTimeInterval(-30))
            try db.save(l)
            let store = try FocusStore(db)
            var s = l.history[0]
            s.project = b
            s.note = "문서 작성"
            try store.replace(s)
            let result = try db.load()
            let t = Totals(result.sessions,now:now,range:Period.all.range(now))
            XCTAssertEqual(t.seconds,120,accuracy:0.001)
            XCTAssertEqual(t.byProject[b],120)
            XCTAssertNil(t.byProject[a])
            s.spans[0].end = now.addingTimeInterval(600)
            XCTAssertThrowsError(try store.replace(s))
            XCTAssertEqual(store.ledger,result)
        }
    }

    func testFailedSwitchKeepsPublishedTimer() async throws {
        try await MainActor.run {
            let db = try Database(url:nil)
            let store = try FocusStore(db)
            try store.change { $0.parallelEnabled = false } // Test the exclusive switch transaction.
            try store.select(nil,newName:"개발")
            let previous = store.ledger
            try db.exec("CREATE TRIGGER disk_error BEFORE INSERT ON sessions BEGIN SELECT RAISE(ABORT, 'no space'); END;")
            XCTAssertThrowsError(try store.select(nil,newName:"회의"))
            XCTAssertEqual(store.ledger, previous)
            XCTAssertNil(store.pending)
            XCTAssertEqual(try db.load(), previous)
        }
    }

    func testShortcutBindingSurvivesBackupAndNameChange() throws {
        var l = Ledger()
        let a = try l.saveProject("A")
        let b = try l.saveProject("B")
        let key = Shortcut(code:18,flags:4608,label:"⌃⇧1")
        l.shortcuts[a.uuidString] = key
        try l.saveProject("X",id:a)
        l.reorder([0],to:2)
        XCTAssertEqual(try Backup.parse(Backup.export(l)).shortcuts[a.uuidString],key)
        l.shortcuts[b.uuidString] = key
        XCTAssertThrowsError(try Backup.export(l))
    }

    @MainActor
    func testWindowHostReleasesClosedControllerAndPreservesFrame() throws {
        let autosave = "TimePocket.test.windowHost.\(UUID().uuidString)"
        defer { UserDefaults.standard.removeObject(forKey: "NSWindow Frame \(autosave)") }

        let window = NSWindow(
            contentRect: NSRect(x: 120, y: 140, width: 1130, height: 740),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        if #available(macOS 26, *) {
            window.styleMask.insert(.fullSizeContentView)
            window.toolbarStyle = .unified
        }
        window.isReleasedWhenClosed = false

        weak var weakFirstHost: NSHostingController<HistoryView>?
        let db = try Database(url: nil)
        let store = try FocusStore(db)
        let historyState = HistoryViewState()
        let savedFrame: NSRect = autoreleasepool {
            let firstHost = NSHostingController(rootView: HistoryView(store: store, state: historyState))
            weakFirstHost = firstHost
            let resized = NSRect(x: 150, y: 160, width: 1300, height: 820)
            WindowHost.attach(firstHost, to: window, frame: resized, minSize: NSSize(width: 790, height: 500), autosaveName: autosave)
            window.layoutIfNeeded()
            XCTAssertEqual(window.frame.size.width, 1300, accuracy: 1)
            XCTAssertEqual(window.frame.size.height, 820, accuracy: 1)
            return WindowHost.detach(from: window, autosaveName: autosave)
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        XCTAssertNil(window.contentViewController)
        XCTAssertNil(weakFirstHost, "Closed window must release its SwiftUI hosting controller")
        XCTAssertEqual(savedFrame.size.width, 1300, accuracy: 1)
        XCTAssertEqual(savedFrame.size.height, 820, accuracy: 1)

        let secondHost = NSHostingController(rootView: HistoryView(store: store, state: historyState))
        WindowHost.attach(secondHost, to: window, frame: savedFrame, minSize: NSSize(width: 790, height: 500), autosaveName: autosave)
        window.layoutIfNeeded()
        XCTAssertEqual(window.frame.size.width, 1300, accuracy: 1)
        XCTAssertEqual(window.frame.size.height, 820, accuracy: 1)
    }

    @MainActor
    func testFocusStoreNeedsTickSkipsIdleSameDayAndWakesOnRunningOrMidnight() throws {
        let db = try Database(url: nil)
        let store = try FocusStore(db)
        let now = store.now
        XCTAssertFalse(store.needsTick(at: now.addingTimeInterval(1)))

        let nextDay = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now))!
        XCTAssertTrue(store.needsTick(at: nextDay))

        try store.select(nil, newName: "Work")
        XCTAssertTrue(store.needsTick(at: store.now.addingTimeInterval(1)))

        try store.toggle()
        XCTAssertFalse(store.needsTick(at: store.now.addingTimeInterval(1)))

        // Saved banner stays visible for 10 seconds before expiring on tick.
        try store.finish()
        XCTAssertNotNil(store.justSaved)
        let savedAt = store.now
        store.tick(at: savedAt.addingTimeInterval(6), uptime: ProcessInfo.processInfo.systemUptime + 6)
        XCTAssertNotNil(store.justSaved)
        store.tick(at: savedAt.addingTimeInterval(10.1), uptime: ProcessInfo.processInfo.systemUptime + 10.1)
        XCTAssertNil(store.justSaved)
    }

    @MainActor
    func testIdleReturnPromptsAndSupportsKeepExcludeContinueAndExcludePause() throws {
        let suite = "TimePocket.tests.idle.\(UUID().uuidString)"
        let prefs = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }

        let db = try Database(url: nil)
        let store = try FocusStore(db, menuBarDefaults: prefs)
        XCTAssertEqual(store.idleThreshold, .ten)

        var currentIdle: TimeInterval = 0
        var revealed = 0
        store.idleSeconds = { currentIdle }
        store.reveal = { revealed += 1 }

        let t0 = Date(timeIntervalSince1970: 1_750_000_000)
        var initial = Ledger()
        let work = try initial.saveProject("Coding")
        try initial.startAlongside(work, at: t0)
        try store.commit(initial, at: t0, uptime: 100)

        // Work actively for 30m -> t0 + 1800, then walk away for 40m -> t0 + 4200.
        currentIdle = 2400
        store.tick(at: t0 + 4200, uptime: 4300)
        // Still away: prompt waits until user returns.
        XCTAssertNil(store.idleNotice)
        XCTAssertEqual(revealed, 0)

        // User returns at t0 + 4202 (input age drops to 2s) -> prompt opens immediately!
        currentIdle = 2
        store.tick(at: t0 + 4202, uptime: 4302)
        let notice = try XCTUnwrap(store.idleNotice)
        XCTAssertEqual(notice.since.timeIntervalSince(t0), 1800, accuracy: 5)
        XCTAssertEqual(notice.awaySeconds, 2402, accuracy: 5)
        XCTAssertEqual(revealed, 1)

        // User works 5 more minutes (t0 + 4502) before clicking "Exclude & Continue":
        // pre-idle 30m + post-return 5m = 35m kept; 40m away gap excluded; timer stays running!
        store.tick(at: t0 + 4502, uptime: 4602)
        try store.discardIdleTime(keepRunning: true)
        XCTAssertNil(store.idleNotice)
        XCTAssertEqual(store.ledger.runningCount, 1)
        XCTAssertEqual(store.elapsed, 2100, accuracy: 5)
        XCTAssertEqual(store.ledger.current?.spans.count, 2)
        try store.ledger.validate(now: t0 + 4502)

        // Second idle cycle -> user chooses "Exclude & Pause": timer pauses at idle start.
        currentIdle = 900
        store.tick(at: t0 + 5402, uptime: 5502)
        currentIdle = 1
        store.tick(at: t0 + 5403, uptime: 5503)
        XCTAssertNotNil(store.idleNotice)
        try store.discardIdleTime(keepRunning: false)
        XCTAssertNil(store.idleNotice)
        XCTAssertEqual(store.ledger.runningCount, 0)
        XCTAssertEqual(store.ledger.current?.pause, .manual)
        XCTAssertEqual(store.elapsed, 2101, accuracy: 5)
        try store.ledger.validate(now: t0 + 5403)
    }

    @MainActor
    func testLiveNoteFlushesOnFinishOrSwitchAndExporterOutputsValidCSVAndSummary() throws {
        let db = try Database(url: nil)
        let store = try FocusStore(db)
        try store.select(nil, newName: "Client, \"Alpha\"")
        let alpha = try XCTUnwrap(store.ledger.projects.first?.id)
        try store.select(nil, newName: "Beta")
        let beta = try XCTUnwrap(store.ledger.projects.last?.id)
        XCTAssertEqual(store.ledger.runningCount, 2)

        // Stage notes on both running timers WITHOUT pressing Return first, then switch exclusively to Beta.
        let alphaSession = try XCTUnwrap(store.ledger.timer(for: alpha)?.session)
        let betaSession = try XCTUnwrap(store.ledger.timer(for: beta)?.session)
        store.stageNote("  Invoice #42, line 1\nline 2  ", for: alphaSession)
        store.stageNote("Deep architecture review", for: betaSession)

        // switchTo(beta) finishes Alpha (preserving its uncommitted staged note!) and keeps only Beta running.
        try store.switchTo(beta)
        XCTAssertEqual(store.ledger.runningCount, 1)
        XCTAssertEqual(store.ledger.current?.project, beta)
        XCTAssertEqual(store.ledger.history.count, 1)
        XCTAssertEqual(store.ledger.history.first?.project, alpha)
        XCTAssertEqual(store.ledger.history.first?.note, "Invoice #42, line 1\nline 2")

        // Add a manual adjustment while Beta is STILL running, and verify CSV + Summary export work mid-run!
        try store.addAdjustment(project: alpha, date: store.now, seconds: 1800, note: "Offline call, \"Q4\"")

        let history = FocusHistory(
            sessions: store.ledger.sessions,
            adjustments: store.ledger.adjustments,
            scope: .all,
            period: .week,
            anchor: store.now,
            now: store.now,
            focusTime: store.time
        )
        let csv = ReportExporter.csv(history: history, ledger: store.ledger, now: store.time, language: .english, includeBOM: false)
        XCTAssertTrue(csv.contains("\"Client, \"\"Alpha\"\"\""), "CSV must RFC-4180 escape commas and quotes: \(csv)")
        XCTAssertTrue(csv.contains("\"Invoice #42, line 1\nline 2\""), "CSV must preserve multiline notes in quotes")
        XCTAssertTrue(csv.contains("adjustment,\"Client, \"\"Alpha\"\"\""), "CSV must include manual adjustments")
        XCTAssertTrue(csv.contains("in_progress"), "CSV must export running timers cleanly without blocking")

        let summaryKO = ReportExporter.summary(
            history: history,
            ledger: store.ledger,
            period: .week,
            anchor: store.now,
            scope: .all,
            language: .korean
        )
        XCTAssertTrue(summaryKO.contains("총 몰입 시간"))
        XCTAssertTrue(summaryKO.contains("Deep architecture review"))
        XCTAssertTrue(summaryKO.contains("Offline call, \"Q4\""))

        // Finishing Beta also commits Beta's staged note into history.
        try store.finish(beta)
        XCTAssertEqual(store.ledger.history.last?.note, "Deep architecture review")
        try store.ledger.validate()
    }
}
