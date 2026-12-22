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

        let updater = AppUpdater(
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
            performSwapAndQuit: { url in
                swappedURL.withLock { $0 = url }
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

        // Recovery blocks install cleanly
        updater.installAvailableUpdate(recoveryActive: true)
        if case .failed = updater.state {} else { XCTFail("Expected recovery failure") }

        // User-initiated check clears dismissal and restores available state
        updater.checkForUpdates(userInitiated: true)
        try await waitUntil { updater.state.availableRelease?.version == AppVersion(1, 4, 0) }
        XCTAssertTrue(updater.shouldShowBanner)

        // One-click install downloads, verifies checksum, stages, and invokes swap+quit
        updater.installAvailableUpdate(recoveryActive: false)
        try await waitUntil { swappedURL.value == stagedTarget }
        XCTAssertEqual(updater.state, .installing(updater.state.availableRelease!))
    }

    @MainActor
    func testUpdaterRejectsChecksumMismatch() async throws {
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
            performSwapAndQuit: { _ in
                XCTFail("Swap must never run on checksum mismatch")
            }
        )

        updater.checkForUpdates(userInitiated: true)
        try await waitUntil { updater.state.availableRelease?.version == AppVersion(1, 4, 0) }
        updater.installAvailableUpdate(recoveryActive: false)
        try await waitUntil {
            if case .failed = updater.state { return true }
            return false
        }
        if case .failed(let msg) = updater.state {
            XCTAssertEqual(msg, L10n.updateChecksumMismatch)
        } else {
            XCTFail("Expected checksum mismatch error")
        }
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
