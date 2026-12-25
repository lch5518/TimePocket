import Foundation

struct AutoBackupStatus: Equatable {
    let count: Int
    let latestDate: Date?
    let latestURL: URL?

    static let empty = AutoBackupStatus(count: 0, latestDate: nil, latestURL: nil)
}

/// Manages local daily rolling JSON snapshots (`TimePocket-auto-YYYY-MM-DD.json`),
/// keeping the most recent `maxRetainedDays` daily files and skipping redundant writes.
final class AutoBackupService {
    static let filePrefix = "TimePocket-auto-"
    static let fileExtension = ".json"
    static let defaultMaxRetainedDays = 7

    let directory: URL
    let maxRetainedDays: Int
    private let fileManager: FileManager
    private let calendar: Calendar
    private var lastWrittenKey: String?
    private var lastWrittenData: Data?

    init(
        directory: URL,
        maxRetainedDays: Int = AutoBackupService.defaultMaxRetainedDays,
        fileManager: FileManager = .default,
        calendar: Calendar = .current
    ) {
        self.directory = directory
        self.maxRetainedDays = max(1, maxRetainedDays)
        self.fileManager = fileManager
        self.calendar = calendar
    }

    func dayKey(for date: Date) -> String {
        Self.dayFormatter(calendar: calendar).string(from: date)
    }

    func fileURL(for date: Date) -> URL {
        directory.appendingPathComponent("\(Self.filePrefix)\(dayKey(for: date))\(Self.fileExtension)")
    }

    /// Writes at most one daily snapshot file `TimePocket-auto-YYYY-MM-DD.json` atomically
    /// and prunes older daily snapshots beyond `maxRetainedDays`.
    /// Returns `true` when the file was written, or `false` when today's file already matches.
    @discardableResult
    func backupIfNeeded(_ ledger: Ledger, at date: Date = Date()) throws -> Bool {
        let key = dayKey(for: date)
        let data = try Backup.exportSnapshot(ledger, now: max(Date(), date))
        let target = directory.appendingPathComponent("\(Self.filePrefix)\(key)\(Self.fileExtension)")

        if lastWrittenKey == key, lastWrittenData == data, fileManager.fileExists(atPath: target.path) {
            try pruneIfNeeded()
            return false
        }

        if fileManager.fileExists(atPath: target.path),
           let existing = try? Data(contentsOf: target),
           existing == data {
            lastWrittenKey = key
            lastWrittenData = data
            try pruneIfNeeded()
            return false
        }

        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: target, options: .atomic)
        lastWrittenKey = key
        lastWrittenData = data
        try pruneIfNeeded()
        return true
    }

    func status() -> AutoBackupStatus {
        let entries = managedFiles()
        return AutoBackupStatus(
            count: entries.count,
            latestDate: entries.last?.date,
            latestURL: entries.last?.url
        )
    }

    func managedFileURLs() -> [URL] {
        managedFiles().map(\.url)
    }

    @discardableResult
    func pruneIfNeeded() throws -> [URL] {
        let entries = managedFiles()
        guard entries.count > maxRetainedDays else { return [] }
        let obsolete = entries.dropLast(maxRetainedDays)
        var removed: [URL] = []
        for entry in obsolete {
            try fileManager.removeItem(at: entry.url)
            removed.append(entry.url)
        }
        return removed
    }

    private struct Entry {
        let key: String
        let date: Date
        let url: URL
    }

    private func managedFiles() -> [Entry] {
        guard let urls = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        let formatter = Self.dayFormatter(calendar: calendar)
        return urls.compactMap { url -> Entry? in
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else {
                return nil
            }
            let name = url.lastPathComponent
            guard name.hasPrefix(Self.filePrefix), name.hasSuffix(Self.fileExtension) else { return nil }
            let start = name.index(name.startIndex, offsetBy: Self.filePrefix.count)
            let end = name.index(name.endIndex, offsetBy: -Self.fileExtension.count)
            guard start < end else { return nil }
            let key = String(name[start..<end])
            guard key.count == 10, let date = formatter.date(from: key), formatter.string(from: date) == key else {
                return nil
            }
            return Entry(key: key, date: date, url: url)
        }
        .sorted { $0.key < $1.key }
    }

    private static func dayFormatter(calendar: Calendar) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }
}
