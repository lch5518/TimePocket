import XCTest
@testable import TimePocket

final class WeeklyGoalAndBackupTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_750_000_000)

    func testWeeklyGoalPersistsAcrossSQLiteAndJSONBackupsAndSupportsLegacyNil() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("TimePocket-goal-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let dbURL = tempDir.appendingPathComponent("goals.sqlite")

        var ledger = Ledger()
        let alpha = try ledger.saveProject("Alpha", color: .blue, weeklyGoalMinutes: .some(600))
        let beta = try ledger.saveProject("Beta", color: .teal)
        try ledger.setWeeklyGoal(90, for: beta)
        let maxGoal = try ledger.saveProject("MaxWeek", weeklyGoalMinutes: .some(Project.maxWeeklyGoalMinutes))

        XCTAssertEqual(ledger.projects.first { $0.id == alpha }?.weeklyGoalMinutes, 600)
        XCTAssertEqual(ledger.projects.first { $0.id == beta }?.weeklyGoalMinutes, 90)
        XCTAssertEqual(ledger.projects.first { $0.id == maxGoal }?.weeklyGoalMinutes, 10_080)

        // Renaming without specifying weeklyGoalMinutes preserves existing target.
        try ledger.saveProject("Alpha Renamed", id: alpha)
        XCTAssertEqual(ledger.projects.first { $0.id == alpha }?.weeklyGoalMinutes, 600)

        // SQLite round-trip
        do {
            let db = try Database(url: dbURL)
            try db.save(ledger)
        }
        let reopened = try Database(url: dbURL).load()
        XCTAssertEqual(reopened, ledger)
        XCTAssertEqual(reopened.projects.first { $0.id == alpha }?.weeklyGoalMinutes, 600)
        XCTAssertEqual(reopened.projects.first { $0.id == beta }?.weeklyGoalMinutes, 90)
        XCTAssertEqual(reopened.projects.first { $0.id == maxGoal }?.weeklyGoalMinutes, 10_080)

        // JSON backup round-trip
        let exported = try Backup.export(reopened)
        let restored = try Backup.parse(exported)
        XCTAssertEqual(restored, reopened)
        XCTAssertEqual(restored.projects.first { $0.id == alpha }?.weeklyGoalMinutes, 600)

        // Clearing via saveProject(.some(nil)), saveProject(.some(0)), and setWeeklyGoal(nil)
        var cleared = restored
        try cleared.saveProject("Alpha Renamed", id: alpha, weeklyGoalMinutes: .some(nil))
        XCTAssertNil(cleared.projects.first { $0.id == alpha }?.weeklyGoalMinutes)
        try cleared.saveProject("Beta", id: beta, weeklyGoalMinutes: .some(0))
        XCTAssertNil(cleared.projects.first { $0.id == beta }?.weeklyGoalMinutes)
        try cleared.setWeeklyGoal(nil, for: maxGoal)
        XCTAssertNil(cleared.projects.first { $0.id == maxGoal }?.weeklyGoalMinutes)
        try cleared.validate(backup: true)

        // Legacy backup without weeklyGoalMinutes decodes cleanly as nil.
        let legacyID = UUID()
        let legacyJSON = """
        {
          "version": 1,
          "projects": [
            { "id": "\(legacyID.uuidString)", "name": "Legacy", "archived": false }
          ],
          "history": [],
          "showName": false,
          "shortcuts": {}
        }
        """
        let legacyLedger = try Backup.parse(Data(legacyJSON.utf8))
        XCTAssertEqual(legacyLedger.projects.count, 1)
        XCTAssertNil(legacyLedger.projects[0].weeklyGoalMinutes)
    }

    func testWeeklyGoalValidationBoundsAndRawDecodedRejection() throws {
        var ledger = Ledger()
        let id = try ledger.saveProject("Work")

        // Bounds on saveProject & setWeeklyGoal
        XCTAssertThrowsError(try ledger.saveProject("BadNeg", weeklyGoalMinutes: .some(-1)))
        XCTAssertThrowsError(try ledger.saveProject("BadOver", weeklyGoalMinutes: .some(10_081)))
        XCTAssertThrowsError(try ledger.setWeeklyGoal(-60, for: id))
        XCTAssertThrowsError(try ledger.setWeeklyGoal(10_081, for: id))
        try ledger.setWeeklyGoal(10_080, for: id)
        try ledger.validate()
        try ledger.setWeeklyGoal(0, for: id)
        XCTAssertNil(ledger.projects[0].weeklyGoalMinutes)

        // Raw-decoded invalid goals (0, negative, > 10080) must be rejected by Ledger.validate & Backup.parse.
        for badGoal in [0, -1, -600, 10_081] {
            let pid = UUID()
            let raw = """
            {
              "version": 1,
              "projects": [
                { "id": "\(pid.uuidString)", "name": "Corrupt", "archived": false, "weeklyGoalMinutes": \(badGoal) }
              ],
              "history": [],
              "showName": false,
              "shortcuts": {}
            }
            """
            XCTAssertThrowsError(try Backup.parse(Data(raw.utf8)), "Expected validation to reject raw weeklyGoalMinutes=\(badGoal)")
        }

        // Input parser checks
        XCTAssertEqual(Project.parseWeeklyGoal(hoursText: "", minutesText: ""), .empty)
        XCTAssertEqual(Project.parseWeeklyGoal(hoursText: "0", minutesText: "0"), .empty)
        XCTAssertEqual(Project.parseWeeklyGoal(hoursText: "10", minutesText: ""), .valid(600))
        XCTAssertEqual(Project.parseWeeklyGoal(hoursText: "6", minutesText: "30"), .valid(390))
        XCTAssertEqual(Project.parseWeeklyGoal(hoursText: "168", minutesText: "0"), .valid(10_080))
        XCTAssertEqual(Project.parseWeeklyGoal(hoursText: "168", minutesText: "1"), .exceedsLimit)
        XCTAssertEqual(Project.parseWeeklyGoal(hoursText: "-2", minutesText: "0"), .invalid)
        XCTAssertEqual(Project.parseWeeklyGoal(hoursText: "abc", minutesText: "15"), .invalid)
    }

    func testWeeklyTargetProgressAndBilingualFormatting() {
        let progress = WeeklyTargetProgress(trackedSeconds: (6 * 60 + 10) * 60, goalMinutes: 600)
        XCTAssertEqual(progress.percent, 62)
        XCTAssertEqual(progress.clampedRatio, 370.0 / 600.0, accuracy: 0.0001)
        XCTAssertEqual(L10n.weeklyTargetProgress(progress, language: .english), "6h 10m of 10h (62%)")
        XCTAssertEqual(L10n.weeklyTargetProgress(progress, language: .korean), "주간 목표 10시간 중 6시간 10분 (62%)")
        XCTAssertEqual(L10n.weeklyTargetBadge(600, language: .english), "10h/wk")
        XCTAssertEqual(L10n.weeklyTargetBadge(600, language: .korean), "주 10시간")

        let exceeded = WeeklyTargetProgress(trackedSeconds: 12 * 3600, goalMinutes: 600)
        XCTAssertEqual(exceeded.percent, 120)
        XCTAssertEqual(exceeded.clampedRatio, 1.0)
    }

    func testExportSnapshotSucceedsDuringParallelTimersAndPomodoroBreaks() throws {
        var ledger = Ledger()
        ledger.showName = true
        ledger.parallelEnabled = true
        ledger.plan = Pomodoro(enabled: true, focusMinutes: 25, shortMinutes: 5, longMinutes: 15, rounds: 4, sound: false)

        let dev = try ledger.saveProject("Development", color: .purple, weeklyGoalMinutes: .some(900))
        let writing = try ledger.saveProject("Writing", color: .green, weeklyGoalMinutes: .some(300))
        ledger.shortcuts[dev.uuidString] = Shortcut(code: 18, flags: 4608, label: "⌃⇧1")

        // Record a completed parallel-overlapping pair of sessions + a manual adjustment.
        try ledger.startAlongside(dev, at: base)
        try ledger.startAlongside(writing, at: base + 300)
        try ledger.finishTimer(dev, at: base + 900)
        try ledger.finishTimer(writing, at: base + 1_200)
        try ledger.addAdjustment(TimeAdjustment(project: dev, date: base + 1_200, seconds: 600, note: "Offline"), now: base + 1_300)

        // Now start multiple concurrent timers AND push one into a Pomodoro break!
        let activeStart = base + 2_000
        try ledger.startAlongside(dev, at: activeStart)
        try ledger.startAlongside(writing, at: activeStart + 100)
        try ledger.advanceTimers(at: activeStart + 1_510) // dev finishes 25m round -> enters short break; writing still running
        try ledger.startAlongside(nil, at: activeStart + 1_520) // unassigned also running

        XCTAssertTrue(ledger.timerInUse)
        XCTAssertEqual(ledger.runningCount, 2)
        XCTAssertNotNil(ledger.timer(for: dev)?.rest)
        XCTAssertEqual(ledger.version, 2)

        // Strict Backup.export still rejects active timers/breaks.
        XCTAssertThrowsError(try Backup.export(ledger, now: activeStart + 1_600))

        // Snapshot export succeeds and round-trips cleanly through Backup.parse!
        let snapshotData = try Backup.exportSnapshot(ledger, now: activeStart + 1_600)
        let parsed = try Backup.parse(snapshotData, now: activeStart + 1_600)

        XCTAssertFalse(parsed.timerInUse)
        XCTAssertNil(parsed.current)
        XCTAssertNil(parsed.additional)
        XCTAssertNil(parsed.lastSeen)
        XCTAssertNil(parsed.pomodoro?.rest)
        XCTAssertEqual(parsed.pomodoro?.completed, 0)
        XCTAssertEqual(parsed.pomodoro?.enabled, true)
        XCTAssertEqual(parsed.pomodoro?.focusMinutes, 25)
        XCTAssertEqual(parsed.pomodoro?.sound, false)
        XCTAssertEqual(parsed.showName, true)
        XCTAssertEqual(parsed.parallelEnabled, true)
        XCTAssertEqual(parsed.shortcuts, ledger.shortcuts)
        XCTAssertEqual(parsed.projects, ledger.projects)
        XCTAssertEqual(parsed.history, ledger.history)
        XCTAssertEqual(parsed.adjustments, ledger.adjustments)
        XCTAssertEqual(parsed.projects.first { $0.id == dev }?.weeklyGoalMinutes, 900)
    }

    func testAutoBackupCreatesDailyFileDeduplicatesSameDayAndPrunesToSevenDays() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("TimePocket-autobackup-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let service = AutoBackupService(directory: tempDir, maxRetainedDays: 7, calendar: calendar)
        XCTAssertEqual(service.status(), .empty)

        var ledger = Ledger()
        let work = try ledger.saveProject("Work", color: .orange, weeklyGoalMinutes: .some(600))
        try ledger.select(work, at: base)
        try ledger.finish(at: base + 1_800)

        // Put an unrelated file in the directory to ensure pruning never deletes user files.
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let unrelated = tempDir.appendingPathComponent("manual-export.json")
        try Data("{}".utf8).write(to: unrelated)

        let day1 = calendar.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 9))!
        XCTAssertTrue(try service.backupIfNeeded(ledger, at: day1))
        let expectedDay1URL = tempDir.appendingPathComponent("TimePocket-auto-2026-06-01.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: expectedDay1URL.path))
        XCTAssertEqual(try Backup.parse(Data(contentsOf: expectedDay1URL), now: day1), ledger)

        // Same day + unchanged snapshot -> deduplicated (no rewrite) in memory AND on a fresh service instance.
        XCTAssertFalse(try service.backupIfNeeded(ledger, at: day1.addingTimeInterval(3_600)))
        let freshService = AutoBackupService(directory: tempDir, maxRetainedDays: 7, calendar: calendar)
        XCTAssertFalse(try freshService.backupIfNeeded(ledger, at: day1.addingTimeInterval(7_200)))

        // Same day + active timer running (completedSnapshot unchanged) -> still deduplicated!
        var withActiveTimer = ledger
        try withActiveTimer.select(work, at: day1.addingTimeInterval(8_000))
        XCTAssertFalse(try service.backupIfNeeded(withActiveTimer, at: day1.addingTimeInterval(8_100)))

        // Same day + new completed session -> updates the single same-day file atomically.
        try withActiveTimer.finish(at: day1.addingTimeInterval(9_000))
        XCTAssertTrue(try service.backupIfNeeded(withActiveTimer, at: day1.addingTimeInterval(9_000)))
        XCTAssertEqual(service.managedFileURLs().count, 1)
        XCTAssertEqual(try Backup.parse(Data(contentsOf: expectedDay1URL), now: day1.addingTimeInterval(9_000)).history.count, 2)

        // Write 10 consecutive days total (June 1..10) -> prunes oldest 3, keeping June 4..10 (7 newest dates).
        for day in 2...10 {
            let stamp = calendar.date(from: DateComponents(year: 2026, month: 6, day: day, hour: 10))!
            XCTAssertTrue(try service.backupIfNeeded(withActiveTimer, at: stamp))
        }

        let remainingNames = service.managedFileURLs().map(\.lastPathComponent)
        XCTAssertEqual(remainingNames, [
            "TimePocket-auto-2026-06-04.json",
            "TimePocket-auto-2026-06-05.json",
            "TimePocket-auto-2026-06-06.json",
            "TimePocket-auto-2026-06-07.json",
            "TimePocket-auto-2026-06-08.json",
            "TimePocket-auto-2026-06-09.json",
            "TimePocket-auto-2026-06-10.json"
        ])
        XCTAssertTrue(FileManager.default.fileExists(atPath: unrelated.path), "Unrelated files must never be pruned")

        let status = service.status()
        XCTAssertEqual(status.count, 7)
        XCTAssertEqual(status.latestURL?.lastPathComponent, "TimePocket-auto-2026-06-10.json")
        XCTAssertTrue(L10n.autoBackupStatusText(status, language: .english).contains("7 snapshots"))
        XCTAssertTrue(L10n.autoBackupStatusText(status, language: .korean).contains("7개"))
    }

    @MainActor
    func testFocusStoreAutoBackupIntegrationUsesInjectedDirectoryOnly() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("TimePocket-store-backup-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // Default init leaves autoBackupDirectory nil and does not create files.
        let defaultStore = try FocusStore(try Database(url: nil))
        XCTAssertNil(defaultStore.autoBackupDirectory)
        XCTAssertEqual(defaultStore.autoBackupStatus, .empty)

        // Injected temporary directory writes on project creation and session finish.
        let db = try Database(url: nil)
        let store = try FocusStore(db, autoBackupDirectory: tempDir)
        XCTAssertEqual(store.autoBackupDirectory, tempDir)
        XCTAssertEqual(store.autoBackupStatus.count, 0)

        try store.change {
            _ = try $0.saveProject("Focus", weeklyGoalMinutes: .some(480))
        }
        XCTAssertEqual(store.autoBackupStatus.count, 1)
        let backupURL = try XCTUnwrap(store.autoBackupStatus.latestURL)
        let afterProject = try Backup.parse(Data(contentsOf: backupURL))
        XCTAssertEqual(afterProject.projects.first?.weeklyGoalMinutes, 480)

        // Starting a timer does not create extra backup files; finishing updates today's snapshot.
        let projectID = try XCTUnwrap(store.ledger.projects.first?.id)
        try store.select(projectID)
        XCTAssertEqual(store.autoBackupStatus.count, 1)
        try store.finish(projectID)
        XCTAssertEqual(store.autoBackupStatus.count, 1)
        let afterFinish = try Backup.parse(Data(contentsOf: backupURL))
        XCTAssertEqual(afterFinish.history.count, 1)
    }
}
