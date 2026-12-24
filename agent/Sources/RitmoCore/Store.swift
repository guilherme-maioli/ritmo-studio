import CSQLite
import Foundation

public protocol SegmentStore: AnyObject {
    func append(_ segments: [Segment], now: Date) throws
    func oldest(limit: Int) throws -> [Segment]
    func remove(ids: [UUID]) throws
    func count() throws -> Int
    func value(for key: String) throws -> String?
    func setValue(_ value: String, for key: String) throws
}

public struct StoreError: Error, CustomStringConvertible {
    public let description: String
}

/// The on-disk queue. Segments stay here until the server confirms them.
public final class SQLiteStore: SegmentStore {
    public static let maxAge: TimeInterval = 30 * 24 * 3600
    /// Keeps the file under about 20 MB (checked in the tests).
    public static let maxRows = 80_000

    private let lock = NSLock()
    private var db: OpaquePointer?
    private let maxRows: Int

    public init(path: String, maxRows: Int = SQLiteStore.maxRows) throws {
        self.maxRows = maxRows
        do {
            try open(path)
        } catch {
            // A damaged file must not stop the agent: set it aside and start again.
            close()
            guard FileManager.default.fileExists(atPath: path) else { throw error }
            for suffix in ["", "-wal", "-shm"] {
                try? FileManager.default.removeItem(atPath: path + ".damaged" + suffix)
                try? FileManager.default.moveItem(atPath: path + suffix, toPath: path + ".damaged" + suffix)
            }
            try open(path)
        }
    }

    deinit { close() }

    private func open(_ path: String) throws {
        guard sqlite3_open(path, &db) == SQLITE_OK else { throw failure() }
        sqlite3_busy_timeout(db, 2000)
        try run("PRAGMA journal_mode = WAL")
        try run("PRAGMA synchronous = NORMAL")
        try run("PRAGMA cache_size = -512")
        try run("""
            CREATE TABLE IF NOT EXISTS segments (
              seq INTEGER PRIMARY KEY, id TEXT NOT NULL UNIQUE, app_id TEXT NOT NULL,
              app_name TEXT NOT NULL, state TEXT NOT NULL, start REAL NOT NULL, end REAL NOT NULL,
              screen_on REAL NOT NULL DEFAULT 1, mouse REAL NOT NULL DEFAULT 0,
              site TEXT NOT NULL DEFAULT '')
            """)
        // Older queues lack these; where the column exists this fails harmlessly.
        try? run("ALTER TABLE segments ADD COLUMN screen_on REAL NOT NULL DEFAULT 1")
        try? run("ALTER TABLE segments ADD COLUMN mouse REAL NOT NULL DEFAULT 0")
        try? run("ALTER TABLE segments ADD COLUMN site TEXT NOT NULL DEFAULT ''")
        try run("CREATE TABLE IF NOT EXISTS kv (key TEXT PRIMARY KEY, value TEXT NOT NULL)")
    }

    private func close() {
        sqlite3_close(db)
        db = nil
    }

    public func append(_ segments: [Segment], now: Date) throws {
        guard !segments.isEmpty else { return }
        try locked {
            try transaction {
                for s in segments {
                    try run("INSERT OR IGNORE INTO segments (id, app_id, app_name, state, start, end, screen_on, mouse, site) VALUES (?,?,?,?,?,?,?,?,?)",
                            [s.id.uuidString, s.app.id, s.app.name, s.state.rawValue,
                             s.start.timeIntervalSince1970, s.end.timeIntervalSince1970,
                             s.screenOn ? 1.0 : 0.0, s.mouseSeconds, s.app.site ?? ""])
                }
                try run("DELETE FROM segments WHERE end < ?", [now.addingTimeInterval(-Self.maxAge).timeIntervalSince1970])
                try run("DELETE FROM segments WHERE seq <= (SELECT max(seq) FROM segments) - ?", [Double(maxRows)])
            }
        }
    }

    public func oldest(limit: Int) throws -> [Segment] {
        try locked {
            var result: [Segment] = []
            try run("SELECT id, app_id, app_name, state, start, end, screen_on, mouse, site FROM segments ORDER BY seq LIMIT ?", [Double(limit)]) { row in
                guard let id = UUID(uuidString: text(row, 0)), let state = ActivityState(rawValue: text(row, 3)) else { return }
                let site = text(row, 8)
                result.append(Segment(
                    id: id, app: AppRef(id: text(row, 1), name: text(row, 2), site: site.isEmpty ? nil : site), state: state,
                    start: Date(timeIntervalSince1970: sqlite3_column_double(row, 4)),
                    end: Date(timeIntervalSince1970: sqlite3_column_double(row, 5)),
                    screenOn: sqlite3_column_double(row, 6) != 0, mouseSeconds: sqlite3_column_double(row, 7)))
            }
            return result
        }
    }

    public func remove(ids: [UUID]) throws {
        try locked {
            try transaction {
                for id in ids { try run("DELETE FROM segments WHERE id = ?", [id.uuidString]) }
            }
        }
    }

    public func count() throws -> Int {
        try locked {
            var n = 0
            try run("SELECT count(*) FROM segments") { n = Int(sqlite3_column_int64($0, 0)) }
            return n
        }
    }

    public func value(for key: String) throws -> String? {
        try locked {
            var value: String?
            try run("SELECT value FROM kv WHERE key = ?", [key]) { value = text($0, 0) }
            return value
        }
    }

    public func setValue(_ value: String, for key: String) throws {
        try locked { try run("INSERT OR REPLACE INTO kv (key, value) VALUES (?, ?)", [key, value]) }
    }

    // MARK: SQLite plumbing

    private func locked<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body()
    }

    private func transaction(_ body: () throws -> Void) throws {
        try run("BEGIN IMMEDIATE")
        do {
            try body()
            try run("COMMIT")
        } catch {
            try? run("ROLLBACK")
            throw error
        }
    }

    private func run(_ sql: String, _ arguments: [Any] = [], row: (OpaquePointer?) -> Void = { _ in }) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { throw failure() }
        defer { sqlite3_finalize(statement) }
        let copy = unsafeBitCast(-1, to: sqlite3_destructor_type.self) // SQLITE_TRANSIENT
        for (i, argument) in arguments.enumerated() {
            if let string = argument as? String {
                sqlite3_bind_text(statement, Int32(i + 1), string, -1, copy)
            } else if let number = argument as? Double {
                sqlite3_bind_double(statement, Int32(i + 1), number)
            }
        }
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: row(statement)
            case SQLITE_DONE: return
            default: throw failure()
            }
        }
    }

    private func text(_ row: OpaquePointer?, _ column: Int32) -> String {
        sqlite3_column_text(row, column).map { String(cString: $0) } ?? ""
    }

    private func failure() -> StoreError {
        StoreError(description: db.map { String(cString: sqlite3_errmsg($0)) } ?? "could not open database")
    }
}
