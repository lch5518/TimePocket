import AppKit
import CryptoKit
import Foundation

struct AppVersion: Comparable, Equatable, Hashable, CustomStringConvertible, Sendable {
    let major: Int
    let minor: Int
    let patch: Int

    init?(parsing raw: String) {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("mac-v") { text.removeFirst(5) }
        else if text.hasPrefix("v") { text.removeFirst(1) }
        guard !text.contains("-"), !text.contains("+") else { return nil }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let a = Int(parts[0]), let b = Int(parts[1]), let c = Int(parts[2]),
              a >= 0, b >= 0, c >= 0,
              parts.allSatisfy({ $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }) else {
            return nil
        }
        major = a
        minor = b
        patch = c
    }

    init(_ major: Int, _ minor: Int, _ patch: Int) {
        self.major = major
        self.minor = minor
        self.patch = patch
    }

    var description: String { "\(major).\(minor).\(patch)" }

    static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        return lhs.patch < rhs.patch
    }
}

struct ReleaseInfo: Equatable, Sendable {
    let version: AppVersion
    let tagName: String
    let notes: String
    let releaseURL: URL
    let dmgName: String
    let dmgURL: URL
    let checksumURL: URL
    let dmgSize: Int64?
}

struct CodeSignatureInfo: Equatable, Sendable {
    let teamIdentifier: String?
    let hasDeveloperIDAuthority: Bool
}

enum UpdateError: Error, Equatable, Sendable {
    case checkFailed
    case downloadFailed
    case checksumMismatch
    case verifyFailed
    case signatureFailed
    case installFailed
    case closeDialogsFirst
    case restartBlocked
    case recoveryRequired
    case custom(String)

    func message(in language: AppLanguage) -> String {
        switch self {
        case .checkFailed:
            return language.choose("Couldn’t check for updates right now.", "지금은 업데이트를 확인할 수 없어요.")
        case .downloadFailed:
            return language.choose("Couldn’t download the update.", "업데이트 파일을 내려받지 못했어요.")
        case .checksumMismatch:
            return language.choose("The downloaded update didn’t match its SHA-256 checksum.", "다운로드한 파일의 SHA-256 체크섬이 일치하지 않아요.")
        case .verifyFailed:
            return language.choose("Couldn’t verify the update package.", "업데이트 패키지를 확인할 수 없어요.")
        case .signatureFailed:
            return language.choose("The update failed Apple Developer ID or notarization verification.", "Apple Developer ID 서명 또는 공증 검증에 실패했어요.")
        case .installFailed:
            return language.choose("Couldn’t prepare the updated app.", "업데이트 앱을 준비하지 못했어요.")
        case .closeDialogsFirst:
            return language.choose("Close any open dialogs or sheets before installing the update.", "열려 있는 창이나 시트를 닫은 뒤 업데이트를 설치해 주세요.")
        case .restartBlocked:
            return language.choose("Time Pocket couldn’t quit to finish installing. Close open dialogs and try again.", "업데이트를 마치기 위해 앱을 종료하지 못했어요. 열려 있는 창을 닫고 다시 시도해 주세요.")
        case .recoveryRequired:
            return language.choose("Review the pending focus end time first.", "확인이 필요한 몰입 시간을 먼저 처리해 주세요.")
        case .custom(let text):
            return text
        }
    }

    static func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if let urlError = error as? URLError, urlError.code == .cancelled { return true }
        let nsError = error as NSError
        return nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled
    }
}

enum UpdateInstaller {
    static let expectedBundleIdentifier = "app.timepocket.mac"
    static let expectedTeamIdentifier = "2T7ZP3279A"
    static let repositoryOwner = "lch5518"
    static let repositoryName = "TimePocket"
    static let releasesEndpoint = URL(string: "https://api.github.com/repos/lch5518/TimePocket/releases?per_page=15")!

    private static let allowedDownloadHosts: Set<String> = [
        "github.com",
        "api.github.com",
        "objects.githubusercontent.com",
        "release-assets.githubusercontent.com",
        "github-releases.githubusercontent.com"
    ]

    static func isAllowedURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased() else { return false }
        return allowedDownloadHosts.contains(host) || host.hasSuffix(".githubusercontent.com")
    }

    private struct GitHubRelease: Decodable {
        struct Asset: Decodable {
            let name: String
            let browser_download_url: String
            let size: Int64?
        }
        let tag_name: String
        let draft: Bool
        let prerelease: Bool
        let body: String?
        let html_url: String
        let assets: [Asset]
    }

    /// Picks the highest stable `mac-vX.Y.Z` release with both an arm64 DMG and matching `.sha256` asset.
    static func parseLatestMacRelease(from data: Data) throws -> ReleaseInfo? {
        let releases = try JSONDecoder().decode([GitHubRelease].self, from: data)
        var best: ReleaseInfo?
        for item in releases {
            guard !item.draft, !item.prerelease,
                  item.tag_name.hasPrefix("mac-v"),
                  let version = AppVersion(parsing: item.tag_name),
                  let htmlURL = URL(string: item.html_url), isAllowedURL(htmlURL) else {
                continue
            }
            let dmgName = "TimePocket-\(version)-arm64.dmg"
            let shaName = dmgName + ".sha256"
            guard let dmgAsset = item.assets.first(where: { $0.name == dmgName }),
                  let shaAsset = item.assets.first(where: { $0.name == shaName }),
                  let dmgURL = URL(string: dmgAsset.browser_download_url), isAllowedURL(dmgURL),
                  let shaURL = URL(string: shaAsset.browser_download_url), isAllowedURL(shaURL) else {
                continue
            }
            let candidate = ReleaseInfo(
                version: version,
                tagName: item.tag_name,
                notes: (item.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                releaseURL: htmlURL,
                dmgName: dmgName,
                dmgURL: dmgURL,
                checksumURL: shaURL,
                dmgSize: dmgAsset.size
            )
            if best == nil || candidate.version > best!.version {
                best = candidate
            }
        }
        return best
    }

    /// Parses standard `shasum -a 256` output (`<64-hex>  <filename>` or `<64-hex> *<filename>`).
    static func parseSHA256(from text: String, expectedFilename: String) -> String? {
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            let parts = line.split(maxSplits: 1, whereSeparator: \.isWhitespace)
            guard parts.count == 2 else { continue }
            let hash = String(parts[0]).lowercased()
            guard hash.count == 64, hash.allSatisfy({ ("0"..."9").contains($0) || ("a"..."f").contains($0) }) else {
                continue
            }
            var name = String(parts[1]).trimmingCharacters(in: .whitespaces)
            if name.hasPrefix("*") { name.removeFirst() }
            if URL(fileURLWithPath: name).lastPathComponent == expectedFilename {
                return hash
            }
        }
        return nil
    }

    static func sha256Hex(of fileURL: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 65_536) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func parseCodeSignatureInfo(from output: String) -> CodeSignatureInfo {
        var team: String?
        var hasDevID = false
        for rawLine in output.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.hasPrefix("TeamIdentifier=") {
                team = String(line.dropFirst("TeamIdentifier=".count))
            } else if line.hasPrefix("Authority=Developer ID Application:") {
                hasDevID = true
            }
        }
        return CodeSignatureInfo(teamIdentifier: team, hasDeveloperIDAuthority: hasDevID)
    }

    static func canReplaceInPlace(bundleURL: URL, fileManager: FileManager = .default) -> Bool {
        guard bundleURL.pathExtension == "app" else { return false }
        let path = bundleURL.path
        if path.contains("/AppTranslocation/") { return false }
        let parent = bundleURL.deletingLastPathComponent()
        if let values = try? parent.resourceValues(forKeys: [.volumeIsReadOnlyKey]),
           values.volumeIsReadOnly == true {
            return false
        }
        return fileManager.isWritableFile(atPath: parent.path) && fileManager.isWritableFile(atPath: path)
    }

    /// Shell script executed by a detached `/bin/sh` process with positional arguments:
    /// $1 = current PID, $2 = installed .app path, $3 = staged .app path, $4 = backup path, $5 = relaunch binary (`/usr/bin/open`)
    static let atomicSwapScript = #"""
set -u
pid="$1"
target="$2"
staged="$3"
backup="$4"
opener="$5"
i=0
while kill -0 "$pid" 2>/dev/null && [ "$i" -lt 150 ]; do
  sleep 0.1
  i=$((i + 1))
done
if kill -0 "$pid" 2>/dev/null; then
  rm -rf "$staged"
  exit 1
fi
rm -rf "$backup"
if mv "$target" "$backup"; then
  if mv "$staged" "$target"; then
    rm -rf "$backup"
    if [ -n "$opener" ]; then
      "$opener" -n "$target" >/dev/null 2>&1 || true
    fi
    exit 0
  else
    mv "$backup" "$target" 2>/dev/null || true
    rm -rf "$staged"
    exit 1
  fi
else
  rm -rf "$staged"
  exit 1
fi
"""#

    struct CommandOutput: Sendable {
        let status: Int32
        let stdout: String
        let stderr: String
    }

    static func runProcess(_ executable: String, arguments: [String]) throws -> CommandOutput {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        try process.run()
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return CommandOutput(
            status: process.terminationStatus,
            stdout: String(data: outData, encoding: .utf8) ?? "",
            stderr: String(data: errData, encoding: .utf8) ?? ""
        )
    }

    /// Mounts the downloaded DMG read-only, verifies bundle ID, version, strict signature,
    /// pinned Team ID, and Apple notarization, then stages a copy beside `targetBundleURL` (or saves DMG for manual install).
    enum PrepareResult: Sendable {
        case staged(URL)
        case manualDMG(URL)
    }

    static func verifyAndStage(
        dmgURL: URL,
        expectedSHA256: String,
        release: ReleaseInfo,
        currentVersion: AppVersion,
        targetBundleURL: URL,
        expectedTeamID: String = expectedTeamIdentifier
    ) throws -> PrepareResult {
        let actualHash = try sha256Hex(of: dmgURL)
        guard actualHash.caseInsensitiveCompare(expectedSHA256) == .orderedSame else {
            throw UpdateError.checksumMismatch
        }

        let fm = FileManager.default
        let mountDir = dmgURL.deletingLastPathComponent().appendingPathComponent("mount", isDirectory: true)
        try fm.createDirectory(at: mountDir, withIntermediateDirectories: true)
        defer {
            _ = try? runProcess("/usr/bin/hdiutil", arguments: ["detach", mountDir.path, "-quiet"])
            if fm.fileExists(atPath: mountDir.appendingPathComponent("Time Pocket.app").path) {
                _ = try? runProcess("/usr/bin/hdiutil", arguments: ["detach", mountDir.path, "-force", "-quiet"])
            }
            try? fm.removeItem(at: mountDir)
        }

        let attach = try runProcess("/usr/bin/hdiutil", arguments: [
            "attach", "-readonly", "-nobrowse", "-noautoopen",
            "-mountpoint", mountDir.path, dmgURL.path
        ])
        guard attach.status == 0 else {
            throw UpdateError.verifyFailed
        }

        let mountedApp = mountDir.appendingPathComponent("Time Pocket.app", isDirectory: true)
        guard fm.fileExists(atPath: mountedApp.path) else {
            throw UpdateError.verifyFailed
        }

        // 1. Verify bundle identifier & version (> currentVersion)
        let plistURL = mountedApp.appendingPathComponent("Contents/Info.plist")
        guard let plistData = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
              let bundleID = plist["CFBundleIdentifier"] as? String,
              bundleID == expectedBundleIdentifier,
              let shortVer = plist["CFBundleShortVersionString"] as? String,
              let parsedVer = AppVersion(parsing: shortVer),
              parsedVer == release.version,
              parsedVer > currentVersion else {
            throw UpdateError.verifyFailed
        }

        // 2. Verify strict deep code signature
        let verifySig = try runProcess("/usr/bin/codesign", arguments: ["--verify", "--deep", "--strict", mountedApp.path])
        guard verifySig.status == 0 else {
            throw UpdateError.signatureFailed
        }

        // 3. Verify pinned Developer ID Team Identifier
        let inspectSig = try runProcess("/usr/bin/codesign", arguments: ["-dvv", mountedApp.path])
        let sigInfo = parseCodeSignatureInfo(from: inspectSig.stdout + "\n" + inspectSig.stderr)
        guard inspectSig.status == 0,
              sigInfo.hasDeveloperIDAuthority,
              sigInfo.teamIdentifier == expectedTeamID else {
            throw UpdateError.signatureFailed
        }

        // 4. Verify Apple notarization / Gatekeeper assessment
        let assess = try runProcess("/usr/sbin/spctl", arguments: ["--assess", "--type", "execute", "--verbose", mountedApp.path])
        guard assess.status == 0 else {
            throw UpdateError.signatureFailed
        }

        // 5. If installed app location is writable, stage an atomic copy on the same filesystem.
        if canReplaceInPlace(bundleURL: targetBundleURL, fileManager: fm) {
            let parent = targetBundleURL.deletingLastPathComponent()
            let stagedURL = parent.appendingPathComponent(".TimePocket-update-\(UUID().uuidString).app", isDirectory: true)
            let copy = try runProcess("/usr/bin/ditto", arguments: [mountedApp.path, stagedURL.path])
            guard copy.status == 0 else {
                try? fm.removeItem(at: stagedURL)
                throw UpdateError.installFailed
            }
            let recheck = try runProcess("/usr/bin/codesign", arguments: ["--verify", "--deep", "--strict", stagedURL.path])
            guard recheck.status == 0 else {
                try? fm.removeItem(at: stagedURL)
                throw UpdateError.signatureFailed
            }
            return .staged(stagedURL)
        }

        // Otherwise copy the verified DMG to ~/Downloads so the user can drag-install safely.
        let downloads = fm.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? fm.temporaryDirectory
        let dest = downloads.appendingPathComponent(release.dmgName)
        if fm.fileExists(atPath: dest.path) { try? fm.removeItem(at: dest) }
        try fm.copyItem(at: dmgURL, to: dest)
        return .manualDMG(dest)
    }

    static func launchAtomicSwap(
        currentPID: Int32,
        targetBundleURL: URL,
        stagedBundleURL: URL,
        openerPath: String = "/usr/bin/open"
    ) throws -> Process {
        let backupURL = targetBundleURL.deletingLastPathComponent()
            .appendingPathComponent(".TimePocket-backup-\(UUID().uuidString).app", isDirectory: true)
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/sh")
        helper.arguments = [
            "-c", atomicSwapScript, "timepocket-updater",
            String(currentPID),
            targetBundleURL.path,
            stagedBundleURL.path,
            backupURL.path,
            openerPath
        ]
        helper.standardInput = FileHandle.nullDevice
        helper.standardOutput = FileHandle.nullDevice
        helper.standardError = FileHandle.nullDevice
        try helper.run()
        return helper
    }
}

private final class DownloadSessionBridge: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let destination: URL
    private let onProgress: @Sendable (Double) -> Void
    private let lock = NSLock()
    private var continuation: CheckedContinuation<URL, Error>?
    private var session: URLSession?
    private var task: URLSessionDownloadTask?

    init(destination: URL, onProgress: @escaping @Sendable (Double) -> Void) {
        self.destination = destination
        self.onProgress = onProgress
    }

    func download(from url: URL, userAgent: String) async throws -> URL {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let config = URLSessionConfiguration.ephemeral
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { cont in
                lock.lock()
                self.session = session
                self.continuation = cont
                let downloadTask = session.downloadTask(with: request)
                self.task = downloadTask
                lock.unlock()
                downloadTask.resume()
            }
        } onCancel: {
            lock.lock()
            let t = self.task
            let s = self.session
            lock.unlock()
            t?.cancel()
            s?.invalidateAndCancel()
        }
    }

    private func finish(_ result: Result<URL, Error>) {
        lock.lock()
        let cont = continuation
        continuation = nil
        let s = session
        session = nil
        task = nil
        lock.unlock()
        s?.finishTasksAndInvalidate()
        cont?.resume(with: result)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let fraction = min(1, max(0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
        onProgress(fraction)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        if let http = downloadTask.response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            finish(.failure(UpdateError.downloadFailed))
            return
        }
        do {
            let fm = FileManager.default
            if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
            try fm.moveItem(at: location, to: destination)
            onProgress(1)
            finish(.success(destination))
        } catch {
            finish(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        finish(.failure(error))
    }
}

@MainActor
final class AppUpdater: ObservableObject {
    enum State: Equatable {
        case idle
        case checking
        case upToDate(Date)
        case available(ReleaseInfo)
        case downloading(ReleaseInfo, progress: Double)
        case verifying(ReleaseInfo)
        case installing(ReleaseInfo)
        case manualInstall(ReleaseInfo, dmgURL: URL)
        case failed(UpdateError, release: ReleaseInfo?)

        var isBusy: Bool {
            switch self {
            case .checking, .downloading, .verifying, .installing: return true
            default: return false
            }
        }

        var availableRelease: ReleaseInfo? {
            switch self {
            case .available(let r), .downloading(let r, _), .verifying(let r), .installing(let r), .manualInstall(let r, _):
                return r
            case .failed(_, let r):
                return r
            default:
                return nil
            }
        }
    }

    private static let autoCheckKey = "TimePocket.autoCheckUpdates"
    private static let lastCheckKey = "TimePocket.lastUpdateCheck"
    static let checkInterval: TimeInterval = 24 * 3600

    let currentVersion: AppVersion
    private let defaults: UserDefaults
    private let bundleURL: URL
    private let fetchData: @Sendable (URL) async throws -> Data
    private let downloadFile: @Sendable (URL, URL, @escaping @Sendable (Double) -> Void) async throws -> URL
    private let stageUpdate: @Sendable (URL, String, ReleaseInfo, AppVersion, URL) throws -> UpdateInstaller.PrepareResult
    private let hasOpenModalOrSheet: @MainActor () -> Bool
    private let launchSwapHelper: @MainActor (URL) throws -> Process?
    private let requestTerminate: @MainActor () -> Void
    private let nowProvider: () -> Date
    private var activeTask: Task<Void, Never>?

    @Published private(set) var state: State = .idle
    @Published var dismissedVersion: AppVersion?
    @Published var autoCheckEnabled: Bool {
        didSet {
            defaults.set(autoCheckEnabled, forKey: Self.autoCheckKey)
        }
    }

    var shouldShowBanner: Bool {
        switch state {
        case .available(let release):
            return dismissedVersion != release.version
        case .failed(_, let release?):
            return dismissedVersion != release.version
        case .downloading, .verifying, .installing, .manualInstall:
            return true
        default:
            return false
        }
    }

    var lastCheckedAt: Date? {
        defaults.object(forKey: Self.lastCheckKey) as? Date
    }

    init(
        currentVersion: AppVersion = AppUpdater.readBundleVersion(),
        defaults: UserDefaults = .standard,
        bundleURL: URL = Bundle.main.bundleURL,
        fetchData: (@Sendable (URL) async throws -> Data)? = nil,
        downloadFile: (@Sendable (URL, URL, @escaping @Sendable (Double) -> Void) async throws -> URL)? = nil,
        stageUpdate: (@Sendable (URL, String, ReleaseInfo, AppVersion, URL) throws -> UpdateInstaller.PrepareResult)? = nil,
        hasOpenModalOrSheet: (@MainActor () -> Bool)? = nil,
        launchSwapHelper: (@MainActor (URL) throws -> Process?)? = nil,
        requestTerminate: (@MainActor () -> Void)? = nil,
        nowProvider: @escaping () -> Date = Date.init
    ) {
        self.currentVersion = currentVersion
        self.defaults = defaults
        self.bundleURL = bundleURL
        self.nowProvider = nowProvider
        if defaults.object(forKey: Self.autoCheckKey) == nil {
            self.autoCheckEnabled = true
        } else {
            self.autoCheckEnabled = defaults.bool(forKey: Self.autoCheckKey)
        }

        let userAgent = "TimePocket-Mac/\(currentVersion)"
        self.fetchData = fetchData ?? { url in
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw UpdateError.checkFailed
            }
            return data
        }
        self.downloadFile = downloadFile ?? { url, destination, onProgress in
            let bridge = DownloadSessionBridge(destination: destination, onProgress: onProgress)
            return try await bridge.download(from: url, userAgent: userAgent)
        }
        self.stageUpdate = stageUpdate ?? { dmgURL, expectedHash, release, current, target in
            try UpdateInstaller.verifyAndStage(
                dmgURL: dmgURL,
                expectedSHA256: expectedHash,
                release: release,
                currentVersion: current,
                targetBundleURL: target
            )
        }
        self.hasOpenModalOrSheet = hasOpenModalOrSheet ?? {
            NSApp.modalWindow != nil || NSApp.windows.contains { $0.attachedSheet != nil }
        }
        self.launchSwapHelper = launchSwapHelper ?? { stagedURL in
            try UpdateInstaller.launchAtomicSwap(
                currentPID: ProcessInfo.processInfo.processIdentifier,
                targetBundleURL: bundleURL,
                stagedBundleURL: stagedURL
            )
        }
        self.requestTerminate = requestTerminate ?? {
            NSApp.terminate(nil)
        }
    }

    nonisolated static func readBundleVersion(_ bundle: Bundle = .main) -> AppVersion {
        let raw = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.6.0"
        return AppVersion(parsing: raw) ?? AppVersion(1, 6, 0)
    }

    func checkIfDue() {
        guard autoCheckEnabled, !state.isBusy else { return }
        if let last = lastCheckedAt, nowProvider().timeIntervalSince(last) < Self.checkInterval {
            return
        }
        checkForUpdates(userInitiated: false)
    }

    func checkForUpdates(userInitiated: Bool) {
        guard !state.isBusy else { return }
        let previousState = state
        state = .checking
        let fetch = fetchData
        let current = currentVersion
        activeTask = Task { [weak self] in
            guard let self else { return }
            do {
                let data = try await fetch(UpdateInstaller.releasesEndpoint)
                try Task.checkCancellation()
                let checked = self.nowProvider()
                self.defaults.set(checked, forKey: Self.lastCheckKey)
                if let latest = try UpdateInstaller.parseLatestMacRelease(from: data), latest.version > current {
                    if userInitiated { self.dismissedVersion = nil }
                    self.state = .available(latest)
                } else {
                    self.state = .upToDate(checked)
                }
            } catch {
                if UpdateError.isCancellation(error) {
                    self.state = previousState
                } else if userInitiated {
                    self.state = .failed(.checkFailed, release: previousState.availableRelease)
                } else {
                    self.state = previousState
                }
            }
            self.activeTask = nil
        }
    }

    func installAvailableUpdate(recoveryActive: Bool = false) {
        guard let release = state.availableRelease else { return }
        if case .manualInstall(_, let dmgURL) = state {
            NSWorkspace.shared.open(dmgURL)
            return
        }
        guard !state.isBusy else { return }
        guard !recoveryActive else {
            state = .failed(.recoveryRequired, release: release)
            return
        }
        guard !hasOpenModalOrSheet() else {
            state = .failed(.closeDialogsFirst, release: release)
            return
        }

        dismissedVersion = nil
        state = .downloading(release, progress: 0)
        let fetch = fetchData
        let download = downloadFile
        let stage = stageUpdate
        let current = currentVersion
        let target = bundleURL

        activeTask = Task { [weak self] in
            guard let self else { return }
            let tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("TimePocket-Update-\(UUID().uuidString)", isDirectory: true)
            do {
                try FileManager.default.createDirectory(
                    at: tempDir,
                    withIntermediateDirectories: true,
                    attributes: [.posixPermissions: 0o700]
                )
                let checksumData = try await fetch(release.checksumURL)
                try Task.checkCancellation()
                guard let checksumText = String(data: checksumData, encoding: .utf8),
                      let expectedHash = UpdateInstaller.parseSHA256(from: checksumText, expectedFilename: release.dmgName) else {
                    throw UpdateError.checksumMismatch
                }

                let dmgPath = tempDir.appendingPathComponent(release.dmgName)
                _ = try await download(release.dmgURL, dmgPath) { [weak self] fraction in
                    Task { @MainActor in
                        guard let self, case .downloading(let active, _) = self.state, active == release else { return }
                        self.state = .downloading(release, progress: fraction)
                    }
                }
                try Task.checkCancellation()

                self.state = .verifying(release)
                let prepared = try await Task.detached(priority: .userInitiated) {
                    try stage(dmgPath, expectedHash, release, current, target)
                }.value
                if Task.isCancelled {
                    if case .staged(let stagedURL) = prepared {
                        try? FileManager.default.removeItem(at: stagedURL)
                    }
                    throw CancellationError()
                }

                try? FileManager.default.removeItem(at: tempDir)

                switch prepared {
                case .staged(let stagedURL):
                    if self.hasOpenModalOrSheet() {
                        try? FileManager.default.removeItem(at: stagedURL)
                        self.state = .failed(.closeDialogsFirst, release: release)
                        break
                    }
                    self.state = .installing(release)
                    let helper: Process?
                    do {
                        helper = try self.launchSwapHelper(stagedURL)
                    } catch {
                        try? FileManager.default.removeItem(at: stagedURL)
                        throw UpdateError.installFailed
                    }
                    self.requestTerminate()
                    // NSApp.terminate exits synchronously when accepted; if execution reaches here,
                    // termination was ignored (e.g. an attached sheet or cancelled save). Clean up and recover.
                    helper?.terminate()
                    try? FileManager.default.removeItem(at: stagedURL)
                    self.state = .failed(.restartBlocked, release: release)
                case .manualDMG(let savedDMG):
                    self.state = .manualInstall(release, dmgURL: savedDMG)
                    NSWorkspace.shared.open(savedDMG)
                }
            } catch {
                try? FileManager.default.removeItem(at: tempDir)
                if UpdateError.isCancellation(error) {
                    self.state = .available(release)
                } else if let updateError = error as? UpdateError {
                    self.state = .failed(updateError, release: release)
                } else {
                    self.state = .failed(.custom(error.localizedDescription), release: release)
                }
            }
            self.activeTask = nil
        }
    }

    func cancel() {
        activeTask?.cancel()
        activeTask = nil
    }

    func dismissBanner() {
        if let release = state.availableRelease {
            dismissedVersion = release.version
        }
    }
}
