import XCTest
@testable import TimePocket

final class TimeAdjustmentTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/New_York")!
        return value
    }

    private func date(_ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2025, month: month, day: day, hour: hour, minute: minute))!
    }

    func testLegacyBackupWithoutTimeAdjustmentsDecodesAsEmpty() throws {
        var original = Ledger()
        let project = try original.saveProject("Writing")
        let start = date(12, 10, 9)
        try original.select(project, at: start)
        try original.finish(at: start.addingTimeInterval(1800))
        let raw = try Backup.export(original)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: raw) as? [String: Any])
        json.removeValue(forKey: "timeAdjustments")
        let legacyData = try JSONSerialization.data(withJSONObject: json)

        let decoded = try Backup.parse(legacyData)
        XCTAssertNil(decoded.timeAdjustments)
        XCTAssertTrue(decoded.adjustments.isEmpty)
        XCTAssertEqual(decoded.history, original.history)
        XCTAssertEqual(decoded.projects, original.projects)
    }

    func testPositiveAdjustmentUpdatesTotalsHistoryLifetimePreviousAndStoreToday() async throws {
        var ledger = Ledger()
        let a = try ledger.saveProject("Alpha")
        let b = try ledger.saveProject("Beta")
        let dec21 = date(12, 21, 10) // Sunday (previous week)
        let dec22 = date(12, 22, 10) // Monday (current week)
        let now = date(12, 22, 15)

        try ledger.select(a, at: dec22)
        try ledger.finish(at: dec22.addingTimeInterval(3600))
        try ledger.addAdjustment(
            TimeAdjustment(project: a, date: dec21, seconds: 1800, note: "Offline reading", createdAt: dec21),
            now: now, calendar: calendar
        )
        try ledger.addAdjustment(
            TimeAdjustment(project: a, date: dec22, seconds: 900, note: "Whiteboard", createdAt: dec22.addingTimeInterval(60)),
            now: now, calendar: calendar
        )
        try ledger.addAdjustment(
            TimeAdjustment(project: b, date: dec22, seconds: 600, note: "Sync", createdAt: dec22.addingTimeInterval(120)),
            now: now, calendar: calendar
        )

        let week = FocusHistory(sessions: ledger.sessions, adjustments: ledger.adjustments,
                                scope: .project(a), period: .week, anchor: dec22,
                                now: now, focusTime: now, calendar: calendar)
        XCTAssertEqual(week.totals.seconds, 4500)
        XCTAssertEqual(week.totals.byProject[a], 4500)
        XCTAssertEqual(week.totals.count, 1)
        XCTAssertEqual(week.lifetime, 6300)
        XCTAssertEqual(week.previous, 1800)
        XCTAssertEqual(week.days.suffix(2).map(\.seconds), [1800, 4500])
        XCTAssertEqual(week.allProjects.seconds, 5100)
        XCTAssertEqual(week.allProjects.byProject[b], 600)
        XCTAssertEqual(week.adjustmentRows.count, 1)
        XCTAssertEqual(week.adjustmentRows.first?.note, "Whiteboard")

        let allWeek = FocusHistory(sessions: ledger.sessions, adjustments: ledger.adjustments,
                                   scope: .all, period: .week, anchor: dec22,
                                   now: now, focusTime: now, calendar: calendar)
        XCTAssertEqual(allWeek.adjustmentRows.map(\.note), ["Sync", "Whiteboard"])

        // Verify FocusStore.today reflects positive adjustments and persists to SQLite.
        try await MainActor.run {
            let db = try Database(url: nil)
            let store = try FocusStore(db)
            try store.select(nil, newName: "Focus", start: false)
            let projectID = try XCTUnwrap(store.ledger.projects.first?.id)
            try store.addAdjustment(project: projectID, date: Date(), seconds: 1800, note: "  Offline work  ")
            XCTAssertEqual(store.today.seconds, 1800)
            XCTAssertEqual(store.today.byProject[projectID], 1800)
            XCTAssertEqual(store.today.count, 0)
            XCTAssertEqual(store.ledger.adjustments.first?.note, "Offline work")
            XCTAssertEqual(try db.load(), store.ledger)
        }
    }

    func testSubtractionReducesTotalsAndBinsWithoutMutatingSessions() throws {
        var ledger = Ledger()
        let a = try ledger.saveProject("Design")
        let start = date(12, 21, 9)
        let end = date(12, 21, 11) // 2h session
        try ledger.select(a, at: start)
        try ledger.finish(at: end)
        let originalSessions = ledger.history

        let now = date(12, 21, 14)
        try ledger.addAdjustment(
            TimeAdjustment(project: a, date: date(12, 21, 12), seconds: -1800, note: "Left timer running"),
            now: now, calendar: calendar
        )

        XCTAssertEqual(ledger.history, originalSessions)
        XCTAssertEqual(ledger.history[0].spans, originalSessions[0].spans)

        let history = FocusHistory(sessions: ledger.sessions, adjustments: ledger.adjustments,
                                   scope: .project(a), period: .day, anchor: now,
                                   now: now, focusTime: now, calendar: calendar)
        XCTAssertEqual(history.totals.seconds, 5400)
        XCTAssertEqual(history.totals.byProject[a], 5400)
        XCTAssertEqual(history.totals.count, 1)
        XCTAssertEqual(history.days.last?.seconds, 5400)
    }

    func testSubtractingMoreThanRecordedOnDayIsRejected() throws {
        var ledger = Ledger()
        let a = try ledger.saveProject("Coding")
        let day1 = date(12, 20, 10)
        let day2 = date(12, 21, 10)
        let now = date(12, 21, 12)

        // 2h on Dec 20, 30m on Dec 21
        try ledger.select(a, at: day1)
        try ledger.finish(at: day1.addingTimeInterval(7200))
        try ledger.select(a, at: day2)
        try ledger.finish(at: day2.addingTimeInterval(1800))

        // Subtracting 45m on Dec 21 fails even though Dec 20 has 2h.
        XCTAssertThrowsError(try ledger.addAdjustment(
            TimeAdjustment(project: a, date: day2, seconds: -2700),
            now: now, calendar: calendar
        ))

        // Subtracting exact 30m on Dec 21 succeeds and leaves 0.
        try ledger.addAdjustment(
            TimeAdjustment(project: a, date: day2, seconds: -1800),
            now: now, calendar: calendar
        )
        XCTAssertEqual(ledger.projectDayTotal(a, on: day2, at: now, calendar: calendar), 0)

        // Any further subtraction on Dec 21 is rejected.
        XCTAssertThrowsError(try ledger.addAdjustment(
            TimeAdjustment(project: a, date: day2, seconds: -60),
            now: now, calendar: calendar
        ))

        // Active running session counts toward available time for subtraction on that day.
        try ledger.select(a, at: date(12, 21, 11, 30))
        try ledger.addAdjustment(
            TimeAdjustment(project: a, date: now, seconds: -1800),
            now: now, calendar: calendar
        )
        XCTAssertEqual(ledger.projectDayTotal(a, on: now, at: now, calendar: calendar), 0)
    }

    func testParallelOverlapWithManualAdjustmentsPreservesInvariants() throws {
        let a = UUID()
        let b = UUID()
        let day = date(12, 21, 10)
        let now = date(12, 21, 15)
        let range = Period.day.range(day, calendar: calendar)

        // A: 10:00–11:00 (3600s), B: 10:30–11:30 (3600s) -> merged coverage = 5400s, project sum = 7200s
        let sessions = [
            Session(project: a, spans: [Span(start: date(12, 21, 10), end: date(12, 21, 11))]),
            Session(project: b, spans: [Span(start: date(12, 21, 10, 30), end: date(12, 21, 11, 30))])
        ]

        let added = Totals(sessions, now: now, range: range, adjustments: [
            TimeAdjustment(project: a, date: day, seconds: 1800)
        ])
        XCTAssertEqual(added.byProject[a], 5400)
        XCTAssertEqual(added.byProject[b], 3600)
        XCTAssertEqual(added.projectSeconds, 9000)
        XCTAssertEqual(added.seconds, 7200) // 5400 coverage + 1800 adjustment; overlap never double-counted
        XCTAssertGreaterThanOrEqual(added.seconds, 0)
        XCTAssertLessThanOrEqual(added.seconds, added.projectSeconds)

        let subtracted = Totals(sessions, now: now, range: range, adjustments: [
            TimeAdjustment(project: a, date: day, seconds: -1800)
        ])
        XCTAssertEqual(subtracted.byProject[a], 1800)
        XCTAssertEqual(subtracted.byProject[b], 3600)
        XCTAssertEqual(subtracted.projectSeconds, 5400)
        XCTAssertEqual(subtracted.seconds, 3600)
        XCTAssertGreaterThanOrEqual(subtracted.seconds, 0)
        XCTAssertLessThanOrEqual(subtracted.seconds, subtracted.projectSeconds)

        // Clamping safety when total adjustments exceed recorded time (e.g. after session deletion).
        let overSubtracted = Totals(sessions, now: now, range: range, adjustments: [
            TimeAdjustment(project: a, date: day, seconds: -7200),
            TimeAdjustment(project: b, date: day, seconds: -7200)
        ])
        XCTAssertTrue(overSubtracted.byProject.isEmpty)
        XCTAssertEqual(overSubtracted.projectSeconds, 0)
        XCTAssertEqual(overSubtracted.seconds, 0)
    }

    func testAdjustmentsDoNotBleedAcrossDayWeekOrMonthBoundaries() throws {
        let a = UUID()
        let oct31Late = date(10, 31, 23, 59)  // Friday of week Oct 27, last minute of October
        let nov1Early = date(11, 1, 0, 0)     // Saturday of same week, first second of November
        let nov2Late = date(11, 2, 23, 59)    // Sunday end of week Oct 27
        let nov3Early = date(11, 3, 0, 0)     // Monday start of next week
        let now = date(11, 10, 12)

        let adjustments = [
            TimeAdjustment(project: a, date: oct31Late, seconds: 600),
            TimeAdjustment(project: a, date: nov1Early, seconds: 1200),
            TimeAdjustment(project: a, date: nov2Late, seconds: 1800),
            TimeAdjustment(project: a, date: nov3Early, seconds: 2400)
        ]

        let oct31Day = FocusHistory(sessions: [], adjustments: adjustments, scope: .all, period: .day,
                                    anchor: oct31Late, now: now, focusTime: now, calendar: calendar)
        XCTAssertEqual(oct31Day.totals.seconds, 600)

        let nov1Day = FocusHistory(sessions: [], adjustments: adjustments, scope: .all, period: .day,
                                   anchor: nov1Early, now: now, focusTime: now, calendar: calendar)
        XCTAssertEqual(nov1Day.totals.seconds, 1200)
        XCTAssertEqual(nov1Day.previous, 600)

        let week1 = FocusHistory(sessions: [], adjustments: adjustments, scope: .all, period: .week,
                                 anchor: nov1Early, now: now, focusTime: now, calendar: calendar)
        XCTAssertEqual(week1.totals.seconds, 3600) // Oct 31 + Nov 1 + Nov 2

        let week2 = FocusHistory(sessions: [], adjustments: adjustments, scope: .all, period: .week,
                                 anchor: nov3Early, now: now, focusTime: now, calendar: calendar)
        XCTAssertEqual(week2.totals.seconds, 2400)
        XCTAssertEqual(week2.previous, 3600)

        let octMonth = FocusHistory(sessions: [], adjustments: adjustments, scope: .all, period: .month,
                                    anchor: oct31Late, now: now, focusTime: now, calendar: calendar)
        XCTAssertEqual(octMonth.totals.seconds, 600)

        let novMonth = FocusHistory(sessions: [], adjustments: adjustments, scope: .all, period: .month,
                                    anchor: nov3Early, now: now, focusTime: now, calendar: calendar)
        XCTAssertEqual(novMonth.totals.seconds, 5400) // Nov 1 + Nov 2 + Nov 3
        XCTAssertEqual(novMonth.previous, 600)
    }

    func testDeletingAdjustmentRestoresTotalsAndClearsStorageWhenEmpty() throws {
        var ledger = Ledger()
        let a = try ledger.saveProject("Reading")
        let start = date(12, 21, 9)
        let now = date(12, 21, 14)
        try ledger.select(a, at: start)
        try ledger.finish(at: start.addingTimeInterval(3600))
        let range = Period.day.range(now, calendar: calendar)
        let baseline = ledger.total(at: now, in: range)

        let adj = TimeAdjustment(project: a, date: date(12, 21, 12), seconds: 1200, note: "Extra")
        try ledger.addAdjustment(adj, now: now, calendar: calendar)
        XCTAssertEqual(ledger.total(at: now, in: range), baseline + 1200)
        XCTAssertEqual(ledger.timeAdjustments?.count, 1)

        ledger.deleteAdjustment(adj.id)
        XCTAssertEqual(ledger.total(at: now, in: range), baseline)
        XCTAssertNil(ledger.timeAdjustments)
        XCTAssertTrue(ledger.adjustments.isEmpty)
        try ledger.validate()
    }

    func testBackupPreservesValidAdjustmentsAndRejectsInvalidOnes() throws {
        var ledger = Ledger()
        let a = try ledger.saveProject("Research")
        let now = date(12, 21, 14)
        let valid = TimeAdjustment(project: a, date: date(12, 21, 10), seconds: 1800, note: "Notes", createdAt: date(12, 21, 11))
        let unassigned = TimeAdjustment(project: nil, date: date(12, 21, 10), seconds: 600, note: "", createdAt: date(12, 21, 11))
        try ledger.addAdjustment(valid, now: now, calendar: calendar)
        try ledger.addAdjustment(unassigned, now: now, calendar: calendar)

        let exported = try Backup.export(ledger)
        let restored = try Backup.parse(exported)
        XCTAssertEqual(restored, ledger)
        XCTAssertEqual(restored.adjustments, [valid, unassigned])

        // 0 seconds
        var zero = ledger
        zero.timeAdjustments = [TimeAdjustment(project: a, date: date(12, 21, 10), seconds: 0)]
        XCTAssertThrowsError(try zero.validate(backup: true, now: now))

        // > 24 hours
        var tooLong = ledger
        tooLong.timeAdjustments = [TimeAdjustment(project: a, date: date(12, 21, 10), seconds: 86_401)]
        XCTAssertThrowsError(try tooLong.validate(backup: true, now: now))

        var tooNegative = ledger
        tooNegative.timeAdjustments = [TimeAdjustment(project: a, date: date(12, 21, 10), seconds: -86_401)]
        XCTAssertThrowsError(try tooNegative.validate(backup: true, now: now))

        // NaN and Infinity
        var nan = ledger
        nan.timeAdjustments = [TimeAdjustment(project: a, date: date(12, 21, 10), seconds: .nan)]
        XCTAssertThrowsError(try nan.validate(backup: true, now: now))

        var inf = ledger
        inf.timeAdjustments = [TimeAdjustment(project: a, date: date(12, 21, 10), seconds: .infinity)]
        XCTAssertThrowsError(try inf.validate(backup: true, now: now))

        // Missing project
        var missing = ledger
        missing.timeAdjustments = [TimeAdjustment(project: UUID(), date: date(12, 21, 10), seconds: 600)]
        XCTAssertThrowsError(try missing.validate(backup: true, now: now))

        // Future date
        var future = ledger
        future.timeAdjustments = [TimeAdjustment(project: a, date: now.addingTimeInterval(3600), seconds: 600)]
        XCTAssertThrowsError(try future.validate(backup: true, now: now))

        // Duplicate adjustment IDs
        var duplicate = ledger
        duplicate.timeAdjustments = [valid, valid]
        XCTAssertThrowsError(try duplicate.validate(backup: true, now: now))

        // Pre-1970 date
        var preEpoch = ledger
        preEpoch.timeAdjustments = [TimeAdjustment(project: a, date: Date(timeIntervalSince1970: -1), seconds: 600)]
        XCTAssertThrowsError(try preEpoch.validate(backup: true, now: now))
    }

    @MainActor
    func testStoreRejectsAdjustmentDuringRecoveryAndDeletesCleanly() throws {
        let db = try Database(url: nil)
        var initial = Ledger()
        let a = try initial.saveProject("Study")
        let start = Date().addingTimeInterval(-600)
        try initial.select(a, at: start)
        initial.lastSeen = Date().addingTimeInterval(-300)
        try db.save(initial)

        let store = try FocusStore(db)
        XCTAssertNotNil(store.recovery)
        XCTAssertThrowsError(try store.addAdjustment(project: a, date: Date(), seconds: 600, note: "Blocked"))

        try store.resolve(Date().addingTimeInterval(-200))
        XCTAssertNil(store.recovery)

        try store.addAdjustment(project: a, date: Date(), seconds: 900, note: "Added")
        let addedID = try XCTUnwrap(store.ledger.adjustments.first?.id)
        XCTAssertEqual(store.ledger.adjustments.count, 1)

        try store.deleteAdjustment(addedID)
        XCTAssertNil(store.ledger.timeAdjustments)
        XCTAssertEqual(try db.load(), store.ledger)
    }

    func testSubtractionNeverReducesOtherProjectsAcrossOverlapAndOrphans() throws {
        var ledger = Ledger()
        ledger.version = 2
        let a = try ledger.saveProject("Alpha")
        let b = try ledger.saveProject("Beta")
        let c = try ledger.saveProject("Gamma")
        let now = date(12, 21, 16)
        let dayRange = Period.day.range(now, calendar: calendar)

        // Case 1: Full overlap (A & B both 10:00–11:00), subtract 30m from A -> B stays 60m, wall stays 60m.
        ledger.history = [
            Session(project: a, spans: [Span(start: date(12, 21, 10), end: date(12, 21, 11))]),
            Session(project: b, spans: [Span(start: date(12, 21, 10), end: date(12, 21, 11))])
        ]
        try ledger.addAdjustment(TimeAdjustment(project: a, date: date(12, 21, 12), seconds: -1800), now: now, calendar: calendar)
        let t1 = Totals(ledger.sessions, now: now, range: dayRange, adjustments: ledger.adjustments, calendar: calendar)
        XCTAssertEqual(t1.byProject[a], 1800)
        XCTAssertEqual(t1.byProject[b], 3600)
        XCTAssertEqual(t1.seconds, 3600)
        let h1 = FocusHistory(sessions: ledger.sessions, adjustments: ledger.adjustments, scope: .all, period: .day, anchor: now, now: now, focusTime: now, calendar: calendar)
        XCTAssertEqual(h1.days.last?.seconds, 3600)

        // Case 2: B (10:00–10:30) + C (10:30–11:00) cover A (10:00–11:00); subtract A 60m, add B 30m -> wall = 90m.
        ledger.history = [
            Session(project: a, spans: [Span(start: date(12, 21, 10), end: date(12, 21, 11))]),
            Session(project: b, spans: [Span(start: date(12, 21, 10), end: date(12, 21, 10, 30))]),
            Session(project: c, spans: [Span(start: date(12, 21, 10, 30), end: date(12, 21, 11))])
        ]
        ledger.timeAdjustments = [
            TimeAdjustment(project: a, date: date(12, 21, 12), seconds: -3600),
            TimeAdjustment(project: b, date: date(12, 21, 12), seconds: 1800)
        ]
        let t2 = Totals(ledger.sessions, now: now, range: dayRange, adjustments: ledger.adjustments, calendar: calendar)
        XCTAssertNil(t2.byProject[a])
        XCTAssertEqual(t2.byProject[b], 3600)
        XCTAssertEqual(t2.byProject[c], 1800)
        XCTAssertEqual(t2.seconds, 5400)
        let h2 = FocusHistory(sessions: ledger.sessions, adjustments: ledger.adjustments, scope: .all, period: .day, anchor: now, now: now, focusTime: now, calendar: calendar)
        XCTAssertEqual(h2.days.last?.seconds, 5400)

        // Case 3: A & B overlap 10:00–11:00, C solo 12:00–13:00; subtract A 60m and B 30m -> B=30, C=60 separate -> wall = 90m.
        ledger.history = [
            Session(project: a, spans: [Span(start: date(12, 21, 10), end: date(12, 21, 11))]),
            Session(project: b, spans: [Span(start: date(12, 21, 10), end: date(12, 21, 11))]),
            Session(project: c, spans: [Span(start: date(12, 21, 12), end: date(12, 21, 13))])
        ]
        ledger.timeAdjustments = [
            TimeAdjustment(project: a, date: date(12, 21, 14), seconds: -3600),
            TimeAdjustment(project: b, date: date(12, 21, 14), seconds: -1800)
        ]
        let t3 = Totals(ledger.sessions, now: now, range: dayRange, adjustments: ledger.adjustments, calendar: calendar)
        XCTAssertNil(t3.byProject[a])
        XCTAssertEqual(t3.byProject[b], 1800)
        XCTAssertEqual(t3.byProject[c], 3600)
        XCTAssertEqual(t3.seconds, 5400)

        // Case 4: Both overlapping projects cut to 0 -> wall = 0.
        ledger.history = [
            Session(project: a, spans: [Span(start: date(12, 21, 10), end: date(12, 21, 11))]),
            Session(project: b, spans: [Span(start: date(12, 21, 10), end: date(12, 21, 11))])
        ]
        ledger.timeAdjustments = [
            TimeAdjustment(project: a, date: date(12, 21, 12), seconds: -3600),
            TimeAdjustment(project: b, date: date(12, 21, 12), seconds: -3600)
        ]
        let t4 = Totals(ledger.sessions, now: now, range: dayRange, adjustments: ledger.adjustments, calendar: calendar)
        XCTAssertEqual(t4.seconds, 0)
        XCTAssertTrue(t4.byProject.isEmpty)

        // Case 5: Orphaned negative on A (session deleted) must NOT reduce B or another day's A in the same week.
        ledger.history = [
            Session(project: b, spans: [Span(start: date(12, 22, 10), end: date(12, 22, 11))]),
            Session(project: a, spans: [Span(start: date(12, 23, 10), end: date(12, 23, 11))])
        ]
        ledger.timeAdjustments = [
            TimeAdjustment(project: a, date: date(12, 22, 12), seconds: -1800)
        ]
        let weekRange = Period.week.range(date(12, 23, 12), calendar: calendar)
        let t5 = Totals(ledger.sessions, now: date(12, 23, 16), range: weekRange, adjustments: ledger.adjustments, calendar: calendar)
        XCTAssertEqual(t5.byProject[a], 3600)
        XCTAssertEqual(t5.byProject[b], 3600)
        XCTAssertEqual(t5.seconds, 7200)
    }

    @MainActor
    func testDeletingOrEditingSessionTrimsOrphanedSubtractionsAtomically() throws {
        let db = try Database(url: nil)
        let store = try FocusStore(db)
        var a: UUID!
        var b: UUID!
        try store.change {
            a = try $0.saveProject("Alpha")
            b = try $0.saveProject("Beta")
        }

        // Anchor at yesterday noon so the 60-minute session never crosses midnight even when tests run at 00:01–00:59.
        let end = Calendar.current.startOfDay(for: Date()).addingTimeInterval(-12 * 3600)
        let start = end.addingTimeInterval(-3600) // 11:00–12:00 yesterday on Alpha
        let session = Session(project: a, spans: [Span(start: start, end: end)])
        try store.change { $0.history.append(session) }
        try store.addAdjustment(project: a, date: end, seconds: -1800, note: "Away 30m")
        XCTAssertEqual(store.ledger.adjustments.count, 1)

        // Shortening session from 60m to 20m trims the -30m subtraction down to -20m.
        var shortened = session
        shortened.spans[0].end = start.addingTimeInterval(1200)
        XCTAssertEqual(store.ledger.orphanedSubtractionCount(replacing: session, with: shortened, at: Date()), 1)
        try store.replace(shortened)
        XCTAssertEqual(store.ledger.adjustments.count, 1)
        XCTAssertEqual(try XCTUnwrap(store.ledger.adjustments.first).seconds, -1200, accuracy: 0.01)

        // Reassigning shortened session from Alpha to Beta removes Alpha's now-orphaned -20m subtraction completely.
        var reassigned = shortened
        reassigned.project = b
        XCTAssertEqual(store.ledger.orphanedSubtractionCount(replacing: shortened, with: reassigned, at: Date()), 1)
        try store.replace(reassigned)
        XCTAssertNil(store.ledger.timeAdjustments)

        // Adding a subtraction on Beta then deleting Beta's session removes it atomically.
        try store.addAdjustment(project: b, date: end, seconds: -600, note: "Trim")
        XCTAssertEqual(store.ledger.orphanedSubtractionCount(deleting: reassigned, at: Date()), 1)
        try store.deleteSession(reassigned.id)
        XCTAssertNil(store.ledger.timeAdjustments)
        XCTAssertEqual(try db.load(), store.ledger)
    }

    func testDurationParserCarriesMinutesAndRejectsMalformedInput() {
        XCTAssertEqual(TimeAdjustment.parseDuration(hoursText: "0", minutesText: "90"), .valid(5400))
        XCTAssertEqual(TimeAdjustment.parseDuration(hoursText: "1", minutesText: "90"), .valid(9000))
        XCTAssertEqual(TimeAdjustment.parseDuration(hoursText: " ", minutesText: "30"), .valid(1800))
        XCTAssertEqual(TimeAdjustment.parseDuration(hoursText: "2", minutesText: ""), .valid(7200))
        XCTAssertEqual(TimeAdjustment.parseDuration(hoursText: "24", minutesText: "0"), .valid(86_400))
        XCTAssertEqual(TimeAdjustment.parseDuration(hoursText: "", minutesText: ""), .zero)
        XCTAssertEqual(TimeAdjustment.parseDuration(hoursText: "0", minutesText: "0"), .zero)
        XCTAssertEqual(TimeAdjustment.parseDuration(hoursText: "1.5", minutesText: "0"), .invalid)
        XCTAssertEqual(TimeAdjustment.parseDuration(hoursText: "abc", minutesText: "30"), .invalid)
        XCTAssertEqual(TimeAdjustment.parseDuration(hoursText: "-1", minutesText: "30"), .invalid)
        XCTAssertEqual(TimeAdjustment.parseDuration(hoursText: "24", minutesText: "1"), .exceedsLimit)
        XCTAssertEqual(TimeAdjustment.parseDuration(hoursText: "25", minutesText: "0"), .exceedsLimit)
    }

    func testDailyAdditionCapRespectsRealLocalDayLengthIncludingDST() throws {
        var ledger = Ledger()
        let a = try ledger.saveProject("Alpha")
        let b = try ledger.saveProject("Beta")

        // 2025-03-09 in America/New_York is a 23-hour spring-forward day.
        let dstDay = date(3, 9, 12)
        let now = date(3, 9, 20)
        try ledger.addAdjustment(TimeAdjustment(project: a, date: dstDay, seconds: 22 * 3600), now: now, calendar: calendar)
        try ledger.addAdjustment(TimeAdjustment(project: a, date: dstDay, seconds: 3600), now: now, calendar: calendar)
        // Adding 1 more minute to Alpha exceeds 23h on that DST day -> rejected.
        XCTAssertThrowsError(try ledger.addAdjustment(TimeAdjustment(project: a, date: dstDay, seconds: 60), now: now, calendar: calendar))
        // Beta has its own independent 23h budget on that same day -> allowed.
        XCTAssertNoThrow(try ledger.addAdjustment(TimeAdjustment(project: b, date: dstDay, seconds: 10 * 3600), now: now, calendar: calendar))
    }

    func testAverageSessionExcludesManualAdjustmentsAndAdjustmentOnlyPeriodsSurfaceRows() throws {
        var ledger = Ledger()
        let a = try ledger.saveProject("Alpha")
        let day1 = date(12, 22, 10)
        let day2 = date(12, 23, 10)
        let now = date(12, 23, 15)

        // One 30m session + one 2h manual addition on Dec 22 -> total = 2h 30m, average session MUST stay 30m.
        try ledger.select(a, at: day1)
        try ledger.finish(at: day1.addingTimeInterval(1800))
        try ledger.addAdjustment(TimeAdjustment(project: a, date: day1, seconds: 7200, note: "Offline"), now: now, calendar: calendar)

        let day1History = FocusHistory(sessions: ledger.sessions, adjustments: ledger.adjustments,
                                       scope: .all, period: .day, anchor: day1, now: now, focusTime: now, calendar: calendar)
        XCTAssertEqual(day1History.totals.seconds, 9000)
        XCTAssertEqual(day1History.totals.count, 1)
        XCTAssertEqual(day1History.average, 1800, accuracy: 0.01)

        // Dec 23 has ONLY a manual adjustment -> rows empty, adjustmentRows non-empty, average 0.
        try ledger.addAdjustment(TimeAdjustment(project: a, date: day2, seconds: 2400, note: "Reading"), now: now, calendar: calendar)
        let day2History = FocusHistory(sessions: ledger.sessions, adjustments: ledger.adjustments,
                                       scope: .all, period: .day, anchor: day2, now: now, focusTime: now, calendar: calendar)
        XCTAssertTrue(day2History.rows.isEmpty)
        XCTAssertEqual(day2History.adjustmentRows.count, 1)
        XCTAssertEqual(day2History.totals.seconds, 2400)
        XCTAssertEqual(day2History.average, 0)
    }
}
