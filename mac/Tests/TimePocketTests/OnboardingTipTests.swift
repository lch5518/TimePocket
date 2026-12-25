import ServiceManagement
import XCTest
@testable import TimePocket

final class OnboardingTipTests: XCTestCase {
    private func makeDefaults() throws -> (suite: String, defaults: UserDefaults) {
        let suite = "TimePocket.tests.onboarding.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        return (suite, defaults)
    }

    @MainActor
    func testEmptyInstallDoesNotShowTipCard() throws {
        let (suite, prefs) = try makeDefaults()
        defer { prefs.removePersistentDomain(forName: suite) }

        let db = try Database(url: nil)
        let store = try FocusStore(db, menuBarDefaults: prefs)

        XCTAssertTrue(store.ledger.history.isEmpty)
        XCTAssertFalse(store.shouldShowFirstSessionTip(loginEnabled: false))
        XCTAssertFalse(store.shouldShowFirstSessionTip(loginEnabled: true))

        // Starting a first session without finishing it should still keep the tip hidden.
        try store.select(nil, newName: "Writing")
        XCTAssertTrue(store.ledger.history.isEmpty)
        XCTAssertFalse(store.shouldShowFirstSessionTip(loginEnabled: false))
    }

    @MainActor
    func testFirstCompletedSessionShowsTipUntilBothConfigured() throws {
        let (suite, prefs) = try makeDefaults()
        defer { prefs.removePersistentDomain(forName: suite) }

        let db = try Database(url: nil)
        let store = try FocusStore(db, menuBarDefaults: prefs)

        let start = Date(timeIntervalSince1970: 1_750_000_000)
        var ledger = Ledger()
        let project = try ledger.saveProject("Deep Work")
        try ledger.select(project, at: start)
        try ledger.finish(at: start.addingTimeInterval(1500))
        try store.commit(ledger, at: start.addingTimeInterval(1500), uptime: 1500)

        XCTAssertEqual(store.ledger.history.count, 1)
        // Neither login item nor panel shortcut is set.
        XCTAssertTrue(store.shouldShowFirstSessionTip(loginEnabled: false))
        // Login enabled, panel shortcut still unset.
        XCTAssertTrue(store.shouldShowFirstSessionTip(loginEnabled: true))

        // Panel shortcut set, login still disabled -> still shown.
        let panelKey = Shortcut(code: 18, flags: 4608, label: "⌃⇧1")
        try store.change { $0.shortcuts["panel"] = panelKey }
        XCTAssertTrue(store.shouldShowFirstSessionTip(loginEnabled: false))

        // Both login enabled AND panel shortcut set -> hidden automatically.
        XCTAssertFalse(store.shouldShowFirstSessionTip(loginEnabled: true))

        // Recovery active suppresses the tip even if login is disabled.
        store.requireReview()
        XCTAssertFalse(store.shouldShowFirstSessionTip(loginEnabled: false))
    }

    @MainActor
    func testDismissFirstSessionTipPersistsAcrossReinitialization() throws {
        let (suite, prefs) = try makeDefaults()
        defer { prefs.removePersistentDomain(forName: suite) }

        let db = try Database(url: nil)
        let store = try FocusStore(db, menuBarDefaults: prefs)

        let start = Date(timeIntervalSince1970: 1_750_000_000)
        var ledger = Ledger()
        try ledger.select(nil, at: start)
        try ledger.finish(at: start.addingTimeInterval(600))
        try store.commit(ledger, at: start.addingTimeInterval(600), uptime: 600)

        XCTAssertTrue(store.shouldShowFirstSessionTip(loginEnabled: false))
        store.dismissFirstSessionTip()

        XCTAssertTrue(store.firstSessionTipDismissed)
        XCTAssertTrue(prefs.bool(forKey: FirstSessionOnboarding.dismissedKey))
        XCTAssertFalse(store.shouldShowFirstSessionTip(loginEnabled: false))

        let reopened = try FocusStore(db, menuBarDefaults: prefs)
        XCTAssertTrue(reopened.firstSessionTipDismissed)
        XCTAssertFalse(reopened.shouldShowFirstSessionTip(loginEnabled: false))
        XCTAssertFalse(reopened.shouldShowFirstSessionTip(loginEnabled: true))
    }

    @MainActor
    func testSettingsNavigationShowShortcutsSelectsTabTwo() {
        let nav = SettingsNavigation()
        XCTAssertEqual(nav.tab, 0)

        nav.showShortcuts()
        XCTAssertEqual(nav.tab, 2)

        nav.showGeneral()
        XCTAssertEqual(nav.tab, 0)
    }

    func testLoginStatusAndBilingualStrings() {
        XCTAssertTrue(FirstSessionOnboarding.isLoginConfigured(.enabled))
        XCTAssertTrue(FirstSessionOnboarding.isLoginConfigured(.requiresApproval))
        XCTAssertFalse(FirstSessionOnboarding.isLoginConfigured(.notRegistered))
        XCTAssertFalse(FirstSessionOnboarding.isLoginConfigured(.notFound))

        let previous = UserDefaults.standard.object(forKey: "TimePocket.interfaceLanguage")
        defer { UserDefaults.standard.set(previous, forKey: "TimePocket.interfaceLanguage") }

        AppLanguage.english.save(to: .standard)
        XCTAssertEqual(L10n.firstSessionTipTitle, "Keep Time Pocket within reach")
        XCTAssertEqual(L10n.enableOpenAtLogin, "Enable Open at Login")
        XCTAssertEqual(L10n.setPanelShortcut, "Set Panel Shortcut…")

        AppLanguage.korean.save(to: .standard)
        XCTAssertEqual(L10n.firstSessionTipTitle, "다음에도 바로 시작해 보세요")
        XCTAssertEqual(L10n.enableOpenAtLogin, "로그인 시 자동 실행 켜기")
        XCTAssertEqual(L10n.setPanelShortcut, "패널 단축키 지정…")
    }
}
