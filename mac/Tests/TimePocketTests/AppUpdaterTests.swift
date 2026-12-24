import Foundation
import XCTest
@testable import TimePocket

final class AppUpdaterTests: XCTestCase {
    private func sampleReleasesJSON() -> Data {
        let json = """
        [
          {
            "tag_name": "mobile-v0.9.0",
            "draft": false,
            "prerelease": false,
            "body": "Mobile release",
            "html_url": "https://github.com/lch5518/TimePocket/releases/tag/mobile-v0.9.0",
            "assets": []
          },
          {
            "tag_name": "mac-v1.5.0-preview.1",
            "draft": false,
            "prerelease": true,
            "body": "Preview build",
            "html_url": "https://github.com/lch5518/TimePocket/releases/tag/mac-v1.5.0-preview.1",
            "assets": [
              { "name": "TimePocket-1.5.0-preview.1-arm64.dmg", "browser_download_url": "https://github.com/lch5518/TimePocket/releases/download/mac-v1.5.0-preview.1/TimePocket-1.5.0-preview.1-arm64.dmg", "size": 1700000 }
            ]
          },
          {
            "tag_name": "mac-v1.6.0",
            "draft": true,
            "prerelease": false,
            "body": "Draft build",
            "html_url": "https://github.com/lch5518/TimePocket/releases/tag/mac-v1.6.0",
            "assets": [
              { "name": "TimePocket-1.6.0-arm64.dmg", "browser_download_url": "https://github.com/lch5518/TimePocket/releases/download/mac-v1.6.0/TimePocket-1.6.0-arm64.dmg", "size": 1700000 },
              { "name": "TimePocket-1.6.0-arm64.dmg.sha256", "browser_download_url": "https://github.com/lch5518/TimePocket/releases/download/mac-v1.6.0/TimePocket-1.6.0-arm64.dmg.sha256", "size": 93 }
            ]
          },
          {
            "tag_name": "mac-v1.4.5",
            "draft": false,
            "prerelease": false,
            "body": "Untrusted host",
            "html_url": "https://github.com/lch5518/TimePocket/releases/tag/mac-v1.4.5",
            "assets": [
              { "name": "TimePocket-1.4.5-arm64.dmg", "browser_download_url": "https://evil.example.com/TimePocket-1.4.5-arm64.dmg", "size": 1700000 },
              { "name": "TimePocket-1.4.5-arm64.dmg.sha256", "browser_download_url": "https://github.com/lch5518/TimePocket/releases/download/mac-v1.4.5/TimePocket-1.4.5-arm64.dmg.sha256", "size": 93 }
            ]
          },
          {
            "tag_name": "mac-v1.4.1",
            "draft": false,
            "prerelease": false,
            "body": "Missing checksum asset",
            "html_url": "https://github.com/lch5518/TimePocket/releases/tag/mac-v1.4.1",
            "assets": [
              { "name": "TimePocket-1.4.1-arm64.dmg", "browser_download_url": "https://github.com/lch5518/TimePocket/releases/download/mac-v1.4.1/TimePocket-1.4.1-arm64.dmg", "size": 1700000 }
            ]
          },
          {
            "tag_name": "mac-v1.3.2",
            "draft": false,
            "prerelease": false,
            "body": "Older release",
            "html_url": "https://github.com/lch5518/TimePocket/releases/tag/mac-v1.3.2",
            "assets": [
              { "name": "TimePocket-1.3.2-arm64.dmg", "browser_download_url": "https://github.com/lch5518/TimePocket/releases/download/mac-v1.3.2/TimePocket-1.3.2-arm64.dmg", "size": 1700000 },
              { "name": "TimePocket-1.3.2-arm64.dmg.sha256", "browser_download_url": "https://github.com/lch5518/TimePocket/releases/download/mac-v1.3.2/TimePocket-1.3.2-arm64.dmg.sha256", "size": 93 }
            ]
          },
          {
            "tag_name": "mac-v1.4.0",
            "draft": false,
            "prerelease": false,
            "body": "One-click auto-updates!",
            "html_url": "https://github.com/lch5518/TimePocket/releases/tag/mac-v1.4.0",
            "assets": [
              { "name": "TimePocket-1.4.0-arm64.dmg", "browser_download_url": "https://github.com/lch5518/TimePocket/releases/download/mac-v1.4.0/TimePocket-1.4.0-arm64.dmg", "size": 1750000 },
              { "name": "TimePocket-1.4.0-arm64.dmg.sha256", "browser_download_url": "https://github.com/lch5518/TimePocket/releases/download/mac-v1.4.0/TimePocket-1.4.0-arm64.dmg.sha256", "size": 93 }
            ]
          }
        ]
        """
        return Data(json.utf8)
    }

    func testAppVersionParsingAndComparison() {
        XCTAssertEqual(AppVersion(parsing: "1.3.0"), AppVersion(1, 3, 0))
        XCTAssertEqual(AppVersion(parsing: "mac-v1.10.2"), AppVersion(1, 10, 2))
        XCTAssertEqual(AppVersion(parsing: "v2.0.0"), AppVersion(2, 0, 0))
        XCTAssertTrue(AppVersion(1, 10, 0) > AppVersion(1, 3, 0))
        XCTAssertTrue(AppVersion(2, 0, 0) > AppVersion(1, 9, 9))
        XCTAssertFalse(AppVersion(1, 3, 0) > AppVersion(1, 3, 0))
        XCTAssertNil(AppVersion(parsing: "mac-v1.4.0-preview.1"))
        XCTAssertNil(AppVersion(parsing: "1.4"))
        XCTAssertNil(AppVersion(parsing: "1.4.0-beta"))
        XCTAssertNil(AppVersion(parsing: "abc.def.ghi"))
    }

    func testParseLatestMacReleaseFiltersMonorepoAndSecurityChecks() throws {
        let release = try XCTUnwrap(UpdateInstaller.parseLatestMacRelease(from: sampleReleasesJSON()))
        XCTAssertEqual(release.version, AppVersion(1, 4, 0))
        XCTAssertEqual(release.tagName, "mac-v1.4.0")
        XCTAssertEqual(release.dmgName, "TimePocket-1.4.0-arm64.dmg")
        XCTAssertEqual(release.dmgSize, 1750000)
        XCTAssertEqual(release.notes, "One-click auto-updates!")
    }

    func testSHA256ParsingAndFileHashing() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("TimePocket-SHA-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let file = tempDir.appendingPathComponent("TimePocket-1.4.0-arm64.dmg")
        try Data("time-pocket-dmg-payload".utf8).write(to: file)
        let digest = try UpdateInstaller.sha256Hex(of: file)
        XCTAssertEqual(digest.count, 64)

        let standard = "\(digest)  TimePocket-1.4.0-arm64.dmg\n"
        XCTAssertEqual(UpdateInstaller.parseSHA256(from: standard, expectedFilename: "TimePocket-1.4.0-arm64.dmg"), digest)

        let binaryPrefix = "\(digest.uppercased()) *./dist/TimePocket-1.4.0-arm64.dmg\n"
        XCTAssertEqual(UpdateInstaller.parseSHA256(from: binaryPrefix, expectedFilename: "TimePocket-1.4.0-arm64.dmg"), digest)

        XCTAssertNil(UpdateInstaller.parseSHA256(from: standard, expectedFilename: "Other.dmg"))
        XCTAssertNil(UpdateInstaller.parseSHA256(from: "not-a-valid-hash  TimePocket-1.4.0-arm64.dmg", expectedFilename: "TimePocket-1.4.0-arm64.dmg"))
    }

    func testCodeSignatureInfoParsing() {
        let validOutput = """
        Executable=/Volumes/Time Pocket/Time Pocket.app/Contents/MacOS/TimePocket
        Identifier=app.timepocket.mac
        Authority=Developer ID Application: chang hyeon lee (2T7ZP3279A)
        Authority=Developer ID Certification Authority
        Authority=Apple Root CA
        TeamIdentifier=2T7ZP3279A
        """
        let info = UpdateInstaller.parseCodeSignatureInfo(from: validOutput)
        XCTAssertEqual(info.teamIdentifier, UpdateInstaller.expectedTeamIdentifier)
        XCTAssertTrue(info.hasDeveloperIDAuthority)

        let adHocOutput = """
        Executable=/tmp/Time Pocket.app/Contents/MacOS/TimePocket
        Signature=adhoc
        TeamIdentifier=not set
        """
        let adHoc = UpdateInstaller.parseCodeSignatureInfo(from: adHocOutput)
        XCTAssertEqual(adHoc.teamIdentifier, "not set")
        XCTAssertFalse(adHoc.hasDeveloperIDAuthority)
    }

    func testCanReplaceInPlaceChecks() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("TimePocket-Replace-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let appURL = tempDir.appendingPathComponent("Time Pocket.app", isDirectory: true)
        try FileManager.default.createDirectory(at: appURL, withIntermediateDirectories: true)
        XCTAssertTrue(UpdateInstaller.canReplaceInPlace(bundleURL: appURL))

        let translocated = URL(fileURLWithPath: "/private/var/folders/xx/yy/T/AppTranslocation/1234/d/Time Pocket.app")
        XCTAssertFalse(UpdateInstaller.canReplaceInPlace(bundleURL: translocated))
        XCTAssertFalse(UpdateInstaller.canReplaceInPlace(bundleURL: tempDir.appendingPathComponent("NotAnApp")))
    }

    func testAtomicSwapScriptReplacesBundleCleanly() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("TimePocket-Swap-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let target = tempDir.appendingPathComponent("Time Pocket.app", isDirectory: true)
        let staged = tempDir.appendingPathComponent(".TimePocket-update-test.app", isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: staged, withIntermediateDirectories: true)
        try Data("1.3.0".utf8).write(to: target.appendingPathComponent("version.txt"))
        try Data("1.4.0".utf8).write(to: staged.appendingPathComponent("version.txt"))

        // Spawn a short-lived dummy process so kill -0 returns immediately after exit.
        let dummy = Process()
        dummy.executableURL = URL(fileURLWithPath: "/usr/bin/true")
        try dummy.run()
        dummy.waitUntilExit()

        let helper = try UpdateInstaller.launchAtomicSwap(
            currentPID: dummy.processIdentifier,
            targetBundleURL: target,
            stagedBundleURL: staged,
            openerPath: ""
        )
        helper.waitUntilExit()

        XCTAssertEqual(helper.terminationStatus, 0)
        let newVersion = try String(contentsOf: target.appendingPathComponent("version.txt"), encoding: .utf8)
        XCTAssertEqual(newVersion, "1.4.0")
        XCTAssertFalse(FileManager.default.fileExists(atPath: staged.path))
        let contents = try FileManager.default.contentsOfDirectory(atPath: tempDir.path)
        XCTAssertEqual(contents, ["Time Pocket.app"])
    }

    @MainActor
    func testUpdaterAutoCheckThrottleAndOneClickInstallFlow() async throws {
        let suiteName = "app.timepocket.tests.updater.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var now = Date(timeIntervalSince1970: 1_800_000_000)
        let fetchCount = LockedBox(0)
        let swappedURL = LockedBox<URL?>(nil)
        let releasesData = sampleReleasesJSON()

        let fakePayload = Data("verified-dmg-content".utf8)
        let tempHashFile = FileManager.default.temporaryDirectory.appendingPathComponent("hash-\(UUID().uuidString)")
        try fakePayload.write(to: tempHashFile)
        let expectedDigest = try UpdateInstaller.sha256Hex(of: tempHashFile)
        try? FileManager.default.removeItem(at: tempHashFile)
        let checksumData = Data("\(expectedDigest)  TimePocket-1.4.0-arm64.dmg\n".utf8)

        let stagedTarget = FileManager.default.temporaryDirectory.appendingPathComponent("staged-\(UUID().uuidString).app")
        let sawInstalling = LockedBox(false)
        let terminated = LockedBox(false)

        var updater: AppUpdater!
        updater = AppUpdater(
            currentVersion: AppVersion(1, 3, 0),
            defaults: defaults,
            bundleURL: FileManager.default.temporaryDirectory.appendingPathComponent("Time Pocket.app"),
            fetchData: { url in
                fetchCount.withLock { $0 += 1 }
                if url.pathExtension == "sha256" { return checksumData }
                return releasesData
            },
            downloadFile: { _, dest, onProgress in
                try fakePayload.write(to: dest)
                onProgress(0.5)
                onProgress(1.0)
                return dest
            },
            stageUpdate: { dmgURL, hash, release, current, _ in
                XCTAssertEqual(hash, expectedDigest)
                XCTAssertEqual(release.version, AppVersion(1, 4, 0))
                XCTAssertEqual(current, AppVersion(1, 3, 0))
                XCTAssertTrue(FileManager.default.fileExists(atPath: dmgURL.path))
                return .staged(stagedTarget)
            },
            hasOpenModalOrSheet: { false },
            launchSwapHelper: { url in
                swappedURL.withLock { $0 = url }
                return nil
            },
            requestTerminate: {
                if case .installing = updater.state {
                    sawInstalling.withLock { $0 = true }
                }
                terminated.withLock { $0 = true }
            },
            nowProvider: { now }
        )

        // Respects disabled auto-check
        updater.autoCheckEnabled = false
        updater.checkIfDue()
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(fetchCount.value, 0)

        // Enabled auto-check fetches and discovers 1.4.0
        updater.autoCheckEnabled = true
        updater.checkIfDue()
        try await waitUntil { updater.state.availableRelease?.version == AppVersion(1, 4, 0) }
        XCTAssertEqual(fetchCount.value, 1)
        XCTAssertTrue(updater.shouldShowBanner)

        // Dismiss banner hides banner in popover while keeping release available
        updater.dismissBanner()
        XCTAssertFalse(updater.shouldShowBanner)
        XCTAssertEqual(updater.state.availableRelease?.version, AppVersion(1, 4, 0))

        // Within 24h, checkIfDue throttles
        now = now.addingTimeInterval(3600)
        updater.checkIfDue()
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(fetchCount.value, 1)

        // Recovery blocks install cleanly while keeping release available for retry
        updater.installAvailableUpdate(recoveryActive: true)
        if case .failed(.recoveryRequired, let rel) = updater.state {
            XCTAssertEqual(rel?.version, AppVersion(1, 4, 0))
        } else {
            XCTFail("Expected recovery failure preserving release")
        }

        // User-initiated check clears dismissal and restores available state
        updater.checkForUpdates(userInitiated: true)
        try await waitUntil {
            if case .available(let rel) = updater.state { return rel.version == AppVersion(1, 4, 0) }
            return false
        }
        XCTAssertTrue(updater.shouldShowBanner)

        // One-click install downloads, verifies checksum, stages, and invokes swap+terminate
        updater.installAvailableUpdate(recoveryActive: false)
        try await waitUntil { terminated.value }
        XCTAssertEqual(swappedURL.value, stagedTarget)
        XCTAssertTrue(sawInstalling.value)
        // Because requestTerminate returns in-process in tests, updater recovers cleanly instead of staying stuck in .installing
        try await waitUntil { !updater.state.isBusy }
        if case .failed(.restartBlocked, let rel) = updater.state {
            XCTAssertEqual(rel?.version, AppVersion(1, 4, 0))
        } else {
            XCTFail("Expected restartBlocked recovery state, got \(updater.state)")
        }
        XCTAssertTrue(updater.shouldShowBanner)
    }

    @MainActor
    func testUpdaterRejectsChecksumMismatchAndKeepsBannerVisible() async throws {
        let suiteName = "app.timepocket.tests.updater.mismatch.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let releasesData = sampleReleasesJSON()
        let badChecksum = Data((String(repeating: "0", count: 64) + "  TimePocket-1.4.0-arm64.dmg\n").utf8)

        let updater = AppUpdater(
            currentVersion: AppVersion(1, 3, 0),
            defaults: defaults,
            bundleURL: FileManager.default.temporaryDirectory.appendingPathComponent("Time Pocket.app"),
            fetchData: { url in
                if url.pathExtension == "sha256" { return badChecksum }
                return releasesData
            },
            downloadFile: { _, dest, onProgress in
                try Data("tampered-bytes".utf8).write(to: dest)
                onProgress(1.0)
                return dest
            },
            stageUpdate: { dmgURL, expectedHash, release, current, target in
                try UpdateInstaller.verifyAndStage(
                    dmgURL: dmgURL,
                    expectedSHA256: expectedHash,
                    release: release,
                    currentVersion: current,
                    targetBundleURL: target
                )
            },
            hasOpenModalOrSheet: { false },
            launchSwapHelper: { _ in
                XCTFail("Swap must never run on checksum mismatch")
                return nil
            },
            requestTerminate: {
                XCTFail("Terminate must never run on checksum mismatch")
            }
        )

        updater.checkForUpdates(userInitiated: true)
        try await waitUntil { updater.state.availableRelease?.version == AppVersion(1, 4, 0) }
        updater.installAvailableUpdate(recoveryActive: false)
        try await waitUntil {
            if case .failed = updater.state { return true }
            return false
        }
        if case .failed(let error, let release) = updater.state {
            XCTAssertEqual(error, .checksumMismatch)
            XCTAssertEqual(error.message(in: .current), L10n.updateChecksumMismatch)
            XCTAssertEqual(release?.version, AppVersion(1, 4, 0))
            XCTAssertTrue(updater.shouldShowBanner)
        } else {
            XCTFail("Expected checksum mismatch error")
        }
    }

    @MainActor
    func testUpdaterCancellationWithURLErrorReturnsToAvailable() async throws {
        let suiteName = "app.timepocket.tests.updater.cancel.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let releasesData = sampleReleasesJSON()
        let checksumData = Data((String(repeating: "a", count: 64) + "  TimePocket-1.4.0-arm64.dmg\n").utf8)

        let updater = AppUpdater(
            currentVersion: AppVersion(1, 3, 0),
            defaults: defaults,
            bundleURL: FileManager.default.temporaryDirectory.appendingPathComponent("Time Pocket.app"),
            fetchData: { url in
                if url.pathExtension == "sha256" { return checksumData }
                return releasesData
            },
            downloadFile: { _, _, _ in
                throw URLError(.cancelled)
            },
            hasOpenModalOrSheet: { false },
            launchSwapHelper: { _ in nil },
            requestTerminate: {}
        )

        updater.checkForUpdates(userInitiated: true)
        try await waitUntil {
            if case .available = updater.state { return true }
            return false
        }
        updater.installAvailableUpdate(recoveryActive: false)
        try await waitUntil { !updater.state.isBusy }

        if case .available(let release) = updater.state {
            XCTAssertEqual(release.version, AppVersion(1, 4, 0))
            XCTAssertTrue(updater.shouldShowBanner)
        } else {
            XCTFail("Cancelling via URLError.cancelled should return to .available, got \(updater.state)")
        }
        XCTAssertTrue(UpdateError.isCancellation(CancellationError()))
        XCTAssertTrue(UpdateError.isCancellation(URLError(.cancelled)))
        XCTAssertTrue(UpdateError.isCancellation(NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled)))
        XCTAssertFalse(UpdateError.isCancellation(URLError(.timedOut)))
    }

    @MainActor
    func testUpdaterBlocksOpenSheetsAndCleansUpHelperWhenRestartBlocked() async throws {
        let suiteName = "app.timepocket.tests.updater.recovery.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("TimePocket-UpdaterRecovery-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let releasesData = sampleReleasesJSON()
        let checksumData = Data((String(repeating: "b", count: 64) + "  TimePocket-1.4.0-arm64.dmg\n").utf8)

        var modalOpen = true
        let stagedApp = tempDir.appendingPathComponent(".TimePocket-update-staged.app", isDirectory: true)
        let helperProcess = LockedBox<Process?>(nil)

        let updater = AppUpdater(
            currentVersion: AppVersion(1, 3, 0),
            defaults: defaults,
            bundleURL: tempDir.appendingPathComponent("Time Pocket.app"),
            fetchData: { url in
                if url.pathExtension == "sha256" { return checksumData }
                return releasesData
            },
            downloadFile: { _, dest, _ in
                try Data("dmg".utf8).write(to: dest)
                return dest
            },
            stageUpdate: { _, _, _, _, _ in
                try FileManager.default.createDirectory(at: stagedApp, withIntermediateDirectories: true)
                return .staged(stagedApp)
            },
            hasOpenModalOrSheet: { modalOpen },
            launchSwapHelper: { _ in
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/bin/sleep")
                proc.arguments = ["30"]
                try proc.run()
                helperProcess.withLock { $0 = proc }
                return proc
            },
            requestTerminate: {
                // Simulates NSApp.terminate returning without quitting (sheet/cancelled save).
            }
        )

        updater.checkForUpdates(userInitiated: true)
        try await waitUntil {
            if case .available = updater.state { return true }
            return false
        }

        // Case 1: modal/sheet already open blocks immediately before downloading
        updater.installAvailableUpdate(recoveryActive: false)
        if case .failed(.closeDialogsFirst, let rel) = updater.state {
            XCTAssertEqual(rel?.version, AppVersion(1, 4, 0))
            XCTAssertTrue(updater.shouldShowBanner)
            XCTAssertFalse(FileManager.default.fileExists(atPath: stagedApp.path))
        } else {
            XCTFail("Expected closeDialogsFirst error, got \(updater.state)")
        }

        // Case 2: modal closes, install runs, terminate returns without quitting -> helper terminated, staged app removed, retryable
        modalOpen = false
        updater.installAvailableUpdate(recoveryActive: false)
        try await waitUntil {
            if case .failed(.restartBlocked, _) = updater.state { return true }
            return false
        }
        let proc = try XCTUnwrap(helperProcess.value)
        proc.waitUntilExit()
        XCTAssertFalse(proc.isRunning)
        XCTAssertFalse(FileManager.default.fileExists(atPath: stagedApp.path))
        XCTAssertFalse(updater.state.isBusy)
        XCTAssertTrue(updater.shouldShowBanner)
    }

    func testUpdateErrorMessagesAreBilingual() {
        let cases: [UpdateError] = [
            .checkFailed, .downloadFailed, .checksumMismatch, .verifyFailed,
            .signatureFailed, .installFailed, .closeDialogsFirst, .restartBlocked, .recoveryRequired
        ]
        for err in cases {
            let en = err.message(in: .english)
            let ko = err.message(in: .korean)
            XCTAssertFalse(en.isEmpty)
            XCTAssertFalse(ko.isEmpty)
            XCTAssertNotEqual(en, ko)
        }
    }

    @MainActor
    func testUpdaterDailyCheckRunsAgainAfterTwentyFourHoursAndNavigationSelectsGeneral() async throws {
        let suiteName = "app.timepocket.tests.updater.daily.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var now = Date(timeIntervalSince1970: 1_800_000_000)
        let fetchCount = LockedBox(0)
        let releasesData = sampleReleasesJSON()

        let updater = AppUpdater(
            currentVersion: AppVersion(1, 4, 0),
            defaults: defaults,
            bundleURL: FileManager.default.temporaryDirectory.appendingPathComponent("Time Pocket.app"),
            fetchData: { _ in
                fetchCount.withLock { $0 += 1 }
                return releasesData
            },
            nowProvider: { now }
        )

        updater.checkIfDue()
        try await waitUntil {
            if case .upToDate = updater.state { return true }
            return false
        }
        XCTAssertEqual(fetchCount.value, 1)

        // Just before 24 hours: throttled
        now = now.addingTimeInterval(AppUpdater.checkInterval - 60)
        updater.checkIfDue()
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(fetchCount.value, 1)

        // Past 24 hours: hourly timer's checkIfDue triggers a fresh check
        now = now.addingTimeInterval(120)
        updater.checkIfDue()
        try await waitUntil { fetchCount.value == 2 }
        XCTAssertEqual(fetchCount.value, 2)

        // Settings navigation switches back to General when Check for Updates is triggered from another tab
        let nav = SettingsNavigation()
        let projectID = UUID()
        nav.showProject(projectID)
        XCTAssertEqual(nav.tab, 1)
        XCTAssertEqual(nav.editingProjectID, projectID)
        nav.showGeneral()
        XCTAssertEqual(nav.tab, 0)
    }

    @MainActor
    private func waitUntil(timeout: Duration = .seconds(3), condition: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            if ContinuousClock.now >= deadline {
                XCTFail("Timed out waiting for condition")
                return
            }
            try await Task.sleep(for: .milliseconds(20))
        }
    }
}

private final class LockedBox<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: T
    init(_ value: T) { storage = value }
    var value: T {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
    func withLock<R>(_ body: (inout T) -> R) -> R {
        lock.lock()
        defer { lock.unlock() }
        return body(&storage)
    }
}
