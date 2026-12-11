import Foundation
import SQLite3

/// A small, dependency-free wrapper around the system SQLite library.
/// Each connection is used from one serial queue; callers go through `read`/`write`.
final class SQLiteDatabase: @unchecked Sendable {
    enum DBError: Error, LocalizedError {
        case open(String), prepare(String), step(String), bind(String)
        var errorDescription: String? {
            switch self {
            case .open(let m), .prepare(let m), .step(let m), .bind(let m): return m
            }
        }
    }

    enum Value {
        case int(Int64), double(Double), text(String), null
    }

    private var handle: OpaquePointer?
    private let queue: DispatchQueue
    let url: URL

    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(url: URL, readOnly: Bool) throws {
        self.url = url
        self.queue = DispatchQueue(label: "sqlite.\(url.lastPathComponent)")
        let flags = readOnly ? SQLITE_OPEN_READONLY : (SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE)
        if sqlite3_open_v2(url.path, &handle, flags | SQLITE_OPEN_FULLMUTEX, nil) != SQLITE_OK {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "open failed"
            sqlite3_close(handle)
            handle = nil
            throw DBError.open(message)
        }
        if !readOnly {
            try execute("PRAGMA journal_mode=WAL;")
            try execute("PRAGMA foreign_keys=ON;")
        }
    }

    deinit { sqlite3_close(handle) }

    func execute(_ sql: String) throws {
        try queue.sync {
            var err: UnsafeMutablePointer<CChar>?
            if sqlite3_exec(handle, sql, nil, nil, &err) != SQLITE_OK {
                let message = err.map { String(cString: $0) } ?? "exec failed"
                sqlite3_free(err)
                throw DBError.step(message)
            }
        }
    }

    /// Runs a query and maps each row.
    func query<T>(_ sql: String, _ args: [Value] = [], map: (Row) throws -> T) throws -> [T] {
        try queue.sync {
            let stmt = try prepare(sql, args)
            defer { sqlite3_finalize(stmt) }
            var out: [T] = []
            while true {
                let rc = sqlite3_step(stmt)
                if rc == SQLITE_ROW { out.append(try map(Row(stmt: stmt))) }
                else if rc == SQLITE_DONE { break }
                else { throw DBError.step(String(cString: sqlite3_errmsg(handle))) }
            }
            return out
        }
    }

    /// Runs a statement that returns no rows.
    func run(_ sql: String, _ args: [Value] = []) throws {
        try queue.sync {
            let stmt = try prepare(sql, args)
            defer { sqlite3_finalize(stmt) }
            let rc = sqlite3_step(stmt)
            guard rc == SQLITE_DONE || rc == SQLITE_ROW else {
                throw DBError.step(String(cString: sqlite3_errmsg(handle)))
            }
        }
    }

    func transaction(_ body: () throws -> Void) throws {
        try execute("BEGIN IMMEDIATE;")
        do {
            try body()
            try execute("COMMIT;")
        } catch {
            try? execute("ROLLBACK;")
            throw error
        }
    }

    private func prepare(_ sql: String, _ args: [Value]) throws -> OpaquePointer? {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw DBError.prepare(String(cString: sqlite3_errmsg(handle)))
        }
        for (i, arg) in args.enumerated() {
            let idx = Int32(i + 1)
            let rc: Int32
            switch arg {
            case .int(let v): rc = sqlite3_bind_int64(stmt, idx, v)
            case .double(let v): rc = sqlite3_bind_double(stmt, idx, v)
            case .text(let v): rc = sqlite3_bind_text(stmt, idx, v, -1, SQLiteDatabase.transient)
            case .null: rc = sqlite3_bind_null(stmt, idx)
            }
            if rc != SQLITE_OK {
                sqlite3_finalize(stmt)
                throw DBError.bind(String(cString: sqlite3_errmsg(handle)))
            }
        }
        return stmt
    }

    struct Row {
        let stmt: OpaquePointer?
        func int(_ i: Int32) -> Int { Int(sqlite3_column_int64(stmt, i)) }
        func double(_ i: Int32) -> Double { sqlite3_column_double(stmt, i) }
        func string(_ i: Int32) -> String {
            guard let c = sqlite3_column_text(stmt, i) else { return "" }
            return String(cString: c)
        }
        func optionalString(_ i: Int32) -> String? {
            sqlite3_column_type(stmt, i) == SQLITE_NULL ? nil : string(i)
        }
    }
}

extension SQLiteDatabase.Value {
    static func i(_ v: Int) -> Self { .int(Int64(v)) }
    static func s(_ v: String) -> Self { .text(v) }
}
