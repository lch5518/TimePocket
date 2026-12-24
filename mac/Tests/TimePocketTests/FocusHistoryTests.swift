import XCTest
@testable import TimePocket

final class FocusHistoryTests: XCTestCase {
    let project = UUID()
    var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/New_York")!
        return value
    }
    func date(_ month: Int, _ day: Int, _ hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }
    func report(_ sessions: [Session], _ period: Period, now: Date,
                scope: HistoryScope = .all, anchor: Date? = nil, cutoff: Date? = nil) -> FocusHistory {
        FocusHistory(sessions: sessions, scope: scope, period: period, anchor: anchor ?? now,
                     now: now, focusTime: cutoff ?? now, calendar: calendar)
    }

    func testWeekCountsSessionsOnceAndExcludesPauses() {
        let session = Session(project: project, spans: [
            Span(start: date(12,20,23), end: date(12,21,1)),
            Span(start: date(12,21,3), end: date(12,21,5))
        ])
        let current = Session(project: project, spans: [Span(start: date(12,21,6))])
        let data = report([session,current], .week, now: date(12,21,9), cutoff: date(12,21,7))
        XCTAssertEqual(data.rows.map(\.id), [current.id,session.id])
        XCTAssertEqual(data.totals.count, 2)
        XCTAssertEqual(data.totals.seconds, 4 * 3600)
        XCTAssertEqual(data.average, 7200)
        XCTAssertEqual(data.lifetime, 5 * 3600)
        XCTAssertEqual(data.previous, 3600)
        XCTAssertEqual(data.days.suffix(2).map(\.seconds), [3600,14400])
        XCTAssertEqual(data.days.count, 25 * 7 + 1)
    }

    func testProjectUnassignedAndAllTimeHaveDifferentScopes() {
        let records = [
            Session(project: project, spans: [Span(start: date(1,2), end: date(1,2,4))]),
            Session(project: project, spans: [Span(start: date(11,1), end: date(11,1,2))]),
            Session(project: nil, spans: [Span(start: date(12,9), end: date(12,9,1))]),
            Session(project: project, spans: [Span(start: date(12,9,1), end: date(12,9,4))])
        ]
        let now = date(12,21)
        let nilOnly = report(records, .month, now: now, scope: .project(nil))
        XCTAssertEqual(nilOnly.totals.seconds, 3600)
        XCTAssertEqual(nilOnly.allProjects.seconds, 14400)
        XCTAssertEqual(nilOnly.previous, 0)
        XCTAssertEqual(nilOnly.days.map(\.seconds).reduce(0,+), 3600)
        let selected = report(records, .month, now: now, scope: .project(project))
        XCTAssertEqual(selected.previous, 3 * 3600) // DST ends on Nov 1.
        XCTAssertEqual(selected.lifetime, 10 * 3600)
        let all = report(records, .all, now: now)
        XCTAssertNil(all.previous)
        XCTAssertEqual(all.totals.seconds, 11 * 3600)
        XCTAssertEqual(all.days.map(\.seconds).reduce(0,+), 7 * 3600)
    }

    func testDaySelectionKeepsGridAnchoredAndRespectsSpringDST() {
        let entry = Session(project: nil, spans: [Span(start: date(3,7,23), end: date(3,9))])
        let data = report([entry], .day, now: date(3,9,4), anchor: date(3,8))
        XCTAssertEqual(data.totals.seconds, 23 * 3600)
        XCTAssertEqual(data.previous, 3600)
        XCTAssertEqual(data.days.suffix(3).map(\.seconds), [3600,23 * 3600,0])
        let today = report([entry], .day, now: date(3,9,4))
        XCTAssertTrue(today.rows.isEmpty)
        XCTAssertEqual(data.days, today.days)
        XCTAssertEqual(today.average, 0)
    }

    func testZeroLengthSessionIsEditableAndDoesNotSkewAverage() {
        let zero = Session(project:nil, spans:[Span(start:date(12,2), end:date(12,2))])
        let data = report([zero], .day, now: date(12,2,8))
        XCTAssertEqual(data.rows, [zero])
        XCTAssertEqual(data.totals.count, 0)
        XCTAssertEqual(data.average, 0)
        XCTAssertEqual(data.previous, 0)
    }

    func testChartDaysStayAlignedWhenDaylightSavingStartsAtMidnight() throws {
        // America/Santiago springs forward at 00:00 -> 01:00 on the first Sunday of September (2026-09-06).
        var santiago = Calendar(identifier: .gregorian)
        santiago.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Santiago"))
        func santiagoDate(_ month: Int, _ day: Int, _ hour: Int) -> Date {
            santiago.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
        }

        let sessions = [
            Session(project: project, spans: [Span(start: santiagoDate(9, 5, 10), end: santiagoDate(9, 5, 11))]),
            Session(project: project, spans: [Span(start: santiagoDate(9, 6, 10), end: santiagoDate(9, 6, 12))]),
            Session(project: project, spans: [Span(start: santiagoDate(9, 7, 10), end: santiagoDate(9, 7, 13))]),
            Session(project: project, spans: [Span(start: santiagoDate(9, 8, 10), end: santiagoDate(9, 8, 11))])
        ]
        let now = santiagoDate(9, 8, 18)
        let data = FocusHistory(sessions: sessions, scope: .all, period: .week, anchor: now,
                                now: now, focusTime: now, calendar: santiago)
        XCTAssertEqual(data.days.suffix(4).map(\.seconds), [3600, 7200, 10800, 3600])
    }
}
