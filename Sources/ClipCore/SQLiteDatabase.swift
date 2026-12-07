import Foundation
import SQLite3

/// `SQLITE_TRANSIENT` tells SQLite to copy bound strings instead of keeping a
/// pointer into Swift memory that may be freed before `step()`.
private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public enum SQLiteError: Error, LocalizedError, Equatable {
    case open(path: String, message: String)
    case prepare(sql: String, message: String)
    case step(message: String)
    case bind(message: String)

    public var errorDescription: String? {
        switch self {
        case let .open(path, message): return "无法打开数据库 \(path)：\(message)"
        case let .prepare(sql, message): return "SQL 准备失败：\(message) [\(sql)]"
        case let .step(message): return "SQL 执行失败：\(message)"
        case let .bind(message): return "参数绑定失败：\(message)"
        }
    }
}

/// Thin, opinionated wrapper around the SQLite C API: enough for this app and
/// small enough to review.
public final class SQLiteDatabase {
    private var handle: OpaquePointer?

    public init(path: String) throws {
        var db: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        let status = sqlite3_open_v2(path, &db, flags, nil)
        guard status == SQLITE_OK, let db else {
            let message = db.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown error"
            if let db { sqlite3_close_v2(db) }
            throw SQLiteError.open(path: path, message: message)
        }
        handle = db
        sqlite3_busy_timeout(db, 3000)
        try execute("PRAGMA journal_mode=WAL;")
        try execute("PRAGMA synchronous=NORMAL;")
    }

    deinit {
        if let handle { sqlite3_close_v2(handle) }
    }

    public var lastErrorMessage: String {
        guard let handle else { return "database closed" }
        return String(cString: sqlite3_errmsg(handle))
    }

    public func execute(_ sql: String) throws {
        guard let handle else { throw SQLiteError.step(message: "database closed") }
        var errorPointer: UnsafeMutablePointer<CChar>?
        let status = sqlite3_exec(handle, sql, nil, nil, &errorPointer)
        guard status == SQLITE_OK else {
            let message = errorPointer.map { String(cString: $0) } ?? lastErrorMessage
            if let errorPointer { sqlite3_free(errorPointer) }
            throw SQLiteError.step(message: message)
        }
        if let errorPointer { sqlite3_free(errorPointer) }
    }

    public func prepare(_ sql: String) throws -> SQLiteStatement {
        guard let handle else { throw SQLiteError.step(message: "database closed") }
        var statement: OpaquePointer?
        let status = sqlite3_prepare_v2(handle, sql, -1, &statement, nil)
        guard status == SQLITE_OK, let statement else {
            throw SQLiteError.prepare(sql: sql, message: lastErrorMessage)
        }
        return SQLiteStatement(statement: statement, database: handle)
    }

    public var lastInsertRowID: Int64 {
        guard let handle else { return 0 }
        return sqlite3_last_insert_rowid(handle)
    }

    /// Number of rows changed by the most recent statement.
    public var changes: Int {
        guard let handle else { return 0 }
        return Int(sqlite3_changes(handle))
    }
}

public final class SQLiteStatement {
    private let statement: OpaquePointer
    private let database: OpaquePointer?

    init(statement: OpaquePointer, database: OpaquePointer?) {
        self.statement = statement
        self.database = database
    }

    deinit {
        sqlite3_finalize(statement)
    }

    private func errorMessage() -> String {
        guard let database else { return "statement error" }
        return String(cString: sqlite3_errmsg(database))
    }

    // MARK: Binding

    public func bind(_ index: Int32, _ value: String?) throws {
        let status: Int32
        if let value {
            status = sqlite3_bind_text(statement, index, value, -1, SQLITE_TRANSIENT)
        } else {
            status = sqlite3_bind_null(statement, index)
        }
        guard status == SQLITE_OK else {
            throw SQLiteError.bind(message: errorMessage())
        }
    }

    public func bind(_ index: Int32, _ value: Int64) throws {
        guard sqlite3_bind_int64(statement, index, value) == SQLITE_OK else {
            throw SQLiteError.bind(message: errorMessage())
        }
    }

    public func bind(_ index: Int32, _ value: Double) throws {
        guard sqlite3_bind_double(statement, index, value) == SQLITE_OK else {
            throw SQLiteError.bind(message: errorMessage())
        }
    }

    public func bind(_ index: Int32, _ value: Bool) throws {
        try bind(index, value ? Int64(1) : Int64(0))
    }

    // MARK: Stepping

    /// Returns `true` while a row is available.
    @discardableResult
    public func step() throws -> Bool {
        switch sqlite3_step(statement) {
        case SQLITE_ROW: return true
        case SQLITE_DONE: return false
        default: throw SQLiteError.step(message: errorMessage())
        }
    }

    public func reset() {
        sqlite3_reset(statement)
        sqlite3_clear_bindings(statement)
    }

    // MARK: Reading

    public func int64(_ index: Int32) -> Int64 {
        sqlite3_column_int64(statement, index)
    }

    public func int(_ index: Int32) -> Int {
        Int(sqlite3_column_int64(statement, index))
    }

    public func double(_ index: Int32) -> Double {
        sqlite3_column_double(statement, index)
    }

    public func bool(_ index: Int32) -> Bool {
        sqlite3_column_int64(statement, index) != 0
    }

    public func string(_ index: Int32) -> String? {
        guard let pointer = sqlite3_column_text(statement, index) else { return nil }
        return String(cString: pointer)
    }
}