import XCTest
@testable import TimePocket

final class LocalizationTests: XCTestCase {
    func testDefaultAndRememberedLanguage() throws {
        let id = "TimePocket.tests.\(UUID().uuidString)"
        let prefs = try XCTUnwrap(UserDefaults(suiteName:id))
        defer { prefs.removePersistentDomain(forName:id) }
        XCTAssertEqual(AppLanguage.read(from:prefs, preferredLanguages:["en-US"]), .english)
        XCTAssertEqual(AppLanguage.read(from:prefs, preferredLanguages:["ko-KR", "en-US"]), .korean)
        XCTAssertEqual(AppLanguage.read(from:prefs, preferredLanguages:["ja-JP"]), .english)
        AppLanguage.korean.save(to:prefs)
        XCTAssertEqual(AppLanguage.read(from:try XCTUnwrap(UserDefaults(suiteName:id)), preferredLanguages:["en-US"]), .korean)
        AppLanguage.english.save(to:prefs)
        XCTAssertEqual(AppLanguage.read(from:prefs, preferredLanguages:["ko-KR"]), .english)
        prefs.set("unsupported", forKey:"TimePocket.interfaceLanguage")
        XCTAssertEqual(AppLanguage.read(from:prefs, preferredLanguages:["ko-KR"]), .english)
    }

    func testLocalizedTimeLabels() {
        let samples: [(Int,String,String)] = [(0,"0m","0분"),(27,"27s","27초"),(125,"2m","2분"),(3601,"1h","1시간"),(4530,"1h 15m","1시간 15분")]
        for (duration,en,ko) in samples {
            XCTAssertEqual(Clock.brief(Double(duration),language:.english),en)
            XCTAssertEqual(Clock.brief(Double(duration),language:.korean),ko)
        }
        XCTAssertEqual(AppLanguage.english.sessions(1),"1 session")
        XCTAssertEqual(AppLanguage.english.sessions(2),"2 sessions")
        XCTAssertEqual(AppLanguage.korean.sessions(2),"2건")
        let sample = Date(timeIntervalSince1970:1_700_000_000)
        XCTAssertNotEqual(Period.day.title(sample,language:.english), Period.day.title(sample,language:.korean))
        XCTAssertEqual(Clock.full(4530),"01:15:30")
    }

    @MainActor
    func testChangingLanguageWhileRunningDoesNotAlterDataOrUndo() async throws {
        // The executable test suite has its own defaults domain. Leave it as found.
        let previous = UserDefaults.standard.object(forKey:"TimePocket.interfaceLanguage")
        defer { UserDefaults.standard.set(previous,forKey:"TimePocket.interfaceLanguage") }
        let db = try Database(url:nil)
        let store = try FocusStore(db)
        store.language = .english
        try store.select(nil,newName:"기록")
        try store.select(nil,newName:"Meetings")
        let original = store.ledger
        let before = store.pending?.afterID
        var refreshes = 0
        store.languageChanged = { refreshes += 1 }
        XCTAssertEqual(L10n.settings,"Settings")
        XCTAssertEqual(store.ledger.name(nil),"Unassigned")
        store.language = .korean
        XCTAssertEqual(try FocusStore(db).language,.korean)
        XCTAssertEqual(L10n.settings,"설정")
        XCTAssertEqual(store.ledger.name(nil),"미분류")
        XCTAssertEqual(store.ledger.name(original.projects[0].id),"기록")
        XCTAssertEqual(store.ledger,original)
        XCTAssertEqual(store.pending?.afterID,before)
        XCTAssertEqual(try db.load(),original)
        store.language = .english
        XCTAssertEqual(refreshes,2)
        XCTAssertEqual(store.ledger,original)
    }

    func testExistingBackupsRemainPortable() throws {
        var l = Ledger()
        let project = try l.saveProject("Unassigned")
        try l.select(project,at:Date(timeIntervalSince1970:1_700_000_000))
        try l.finish(at:Date(timeIntervalSince1970:1_700_000_030))
        l.history[0].note = "회의 메모 / 한국어"
        let data = try Backup.export(l)
        XCTAssertFalse(String(decoding:data,as:UTF8.self).contains("interfaceLanguage"))
        XCTAssertEqual(try Backup.parse(data),l)
    }

    func testBackupSummaryMentionsManualAdjustmentsWhenPresent() throws {
        var old = Ledger()
        let a = try old.saveProject("Work")
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        try old.addAdjustment(TimeAdjustment(project: a, date: now, seconds: 1800), now: now)

        let fresh = Ledger()
        let en = AppLanguage.english.backupSummary(old: old, new: fresh)
        let ko = AppLanguage.korean.backupSummary(old: old, new: fresh)
        XCTAssertTrue(en.contains("adjustments 1 → 0"), "Unexpected EN summary: \(en)")
        XCTAssertTrue(ko.contains("시간 조정 1건") && ko.contains("시간 조정 0건"), "Unexpected KO summary: \(ko)")
    }
}
