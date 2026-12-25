import Foundation
import SQLite3

/// The live state and the changed history rows are always committed together.
final class Database {
    private var handle: OpaquePointer?
    private var previous: [UUID: Session] = [:]
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(url: URL?) throws {
        if let url {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        guard sqlite3_open_v2(url?.path ?? ":memory:", &handle,
                              SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else {
            let problem = error()
            sqlite3_close(handle)
            handle = nil
            throw problem
        }
        sqlite3_busy_timeout(handle, 350)
        try exec("PRAGMA locking_mode=EXCLUSIVE; PRAGMA synchronous=FULL; BEGIN EXCLUSIVE; CREATE TABLE IF NOT EXISTS app_state (id INTEGER PRIMARY KEY CHECK(id=1), data BLOB NOT NULL); CREATE TABLE IF NOT EXISTS sessions (id TEXT PRIMARY KEY, data BLOB NOT NULL); COMMIT;")
    }
    deinit { sqlite3_close(handle) }

    private func error() -> Problem {
        guard let handle else { return Problem(L10n.dbNotOpen) }
        return Problem(L10n.dbIssue + String(cString: sqlite3_errmsg(handle)))
    }

    func exec(_ sql: String) throws {
        guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else { throw error() }
    }

    private func read<T: Decodable>(_ sql: String, as: T.Type) throws -> [T] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else { throw error() }
        defer { sqlite3_finalize(statement) }
        var results: [T] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW:
                guard let bytes = sqlite3_column_blob(statement, 0) else { throw Problem(L10n.emptyRecord) }
                let data = Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, 0)))
                results.append(try decoder.decode(T.self, from: data))
            case SQLITE_DONE: return results
            default: throw error()
            }
        }
    }

    func load() throws -> Ledger {
        var state = try read("SELECT data FROM app_state", as: Ledger.self).first ?? Ledger()
        state.history = try read("SELECT data FROM sessions ORDER BY rowid", as: Session.self)
        try state.validate()
        previous = Dictionary(uniqueKeysWithValues: state.history.map { ($0.id,$0) })
        return state
    }

    private func write<T: Encodable>(_ sql: String, data: T) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else { throw error() }
        defer { sqlite3_finalize(statement) }
        let bytes = try encoder.encode(data)
        try bytes.withUnsafeBytes { raw in
            guard sqlite3_bind_blob(statement, 1, raw.baseAddress, Int32(raw.count), nil) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else { throw error() }
        }
    }

    func save(_ state: Ledger) throws {
        var settings = state
        settings.history = []
        let next = Dictionary(uniqueKeysWithValues: state.history.map { ($0.id,$0) })
        try exec("BEGIN IMMEDIATE")
        do {
            for id in previous.keys where next[id] == nil {
                try exec("DELETE FROM sessions WHERE id='\(id.uuidString)'")
            }
            for session in state.history where previous[session.id] != session {
                try write("INSERT OR REPLACE INTO sessions(id,data) VALUES('\(session.id.uuidString)',?)", data: session)
            }
            try write("INSERT OR REPLACE INTO app_state(id,data) VALUES(1,?)", data: settings)
            try exec("COMMIT")
            previous = next
        } catch {
            try? exec("ROLLBACK")
            throw error
        }
    }
}

enum Backup {
    static func export(_ ledger: Ledger, now: Date = Date()) throws -> Data {
        try ledger.validate(backup: true, now: now)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(ledger)
    }
    static func exportSnapshot(_ ledger: Ledger, now: Date = Date()) throws -> Data {
        try export(ledger.completedSnapshot(), now: now)
    }
    static func parse(_ data: Data, now: Date = Date()) throws -> Ledger {
        let state = try JSONDecoder().decode(Ledger.self, from: data)
        try state.validate(backup: true, now: now)
        return state
    }
}
