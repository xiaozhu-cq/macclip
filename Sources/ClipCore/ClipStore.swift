import Foundation

public enum InsertOutcome: Equatable, Sendable {
    case inserted(id: Int64)
    case updated(id: Int64)

    public var id: Int64 {
        switch self {
        case let .inserted(id), let .updated(id): return id
        }
    }
}

/// SQLite-backed clipboard history. One `items` row per distinct content hash,
/// images stored as `<sha256>.png` blobs next to the database.
///
/// Not thread-safe by design: callers serialise access. The app routes every
/// call through `ClipEngine`, which owns a single serial queue, hence the
/// unchecked Sendable conformance.
public final class ClipStore: @unchecked Sendable {
    public let directory: URL
    public let databaseURL: URL
    public let blobDirectory: URL

    private let db: SQLiteDatabase

    public init(directory: URL = ClipStore.defaultDirectory()) throws {
        self.directory = directory
        self.databaseURL = directory.appendingPathComponent("history.sqlite", isDirectory: false)
        self.blobDirectory = directory.appendingPathComponent("blobs", isDirectory: true)

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: blobDirectory, withIntermediateDirectories: true)

        self.db = try SQLiteDatabase(path: databaseURL.path)
        try migrate()
    }

    public static func defaultDirectory() -> URL {
        let base = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent("MacClip", isDirectory: true)
    }

    private static let columns = "id, kind, hash, text, blob, preview, source_app, byte_size, pinned, created_at, last_used_at"

    private func migrate() throws {
        try db.execute("""
            CREATE TABLE IF NOT EXISTS items (
                id           INTEGER PRIMARY KEY AUTOINCREMENT,
                kind         TEXT    NOT NULL,
                hash         TEXT    NOT NULL UNIQUE,
                text         TEXT,
                blob         TEXT,
                preview      TEXT    NOT NULL DEFAULT '',
                source_app   TEXT,
                byte_size    INTEGER NOT NULL DEFAULT 0,
                pinned       INTEGER NOT NULL DEFAULT 0,
                created_at   REAL    NOT NULL,
                last_used_at REAL    NOT NULL
            );
            """)
        try db.execute("CREATE INDEX IF NOT EXISTS idx_items_recent ON items(pinned DESC, created_at DESC);")
        try db.execute("CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT);")
        if try metaValue(forKey: "schema_version") == nil {
            try setMetaValue("1", forKey: "schema_version")
        }
    }

    // MARK: - Insert / update

    /// Inserts a capture; an existing identical payload only bumps its timestamp
    /// so repeated copies do not duplicate history rows.
    @discardableResult
    public func insert(_ payload: ClipPayload, sourceApp: String? = nil, now: Date = Date()) throws -> InsertOutcome {
        let hash = payload.contentHash
        let stamp = now.timeIntervalSince1970

        if let existing = try item(hash: hash) {
            let statement = try db.prepare("""
                UPDATE items
                   SET created_at = ?, last_used_at = ?, source_app = ?, byte_size = ?, preview = ?
                 WHERE id = ?
                """)
            try statement.bind(1, stamp)
            try statement.bind(2, stamp)
            try statement.bind(3, sourceApp ?? existing.sourceApp)
            try statement.bind(4, Int64(payload.byteSize))
            try statement.bind(5, payload.preview)
            try statement.bind(6, existing.id)
            try statement.step()
            return .updated(id: existing.id)
        }

        var blobName: String?
        if let data = payload.blobData, let name = payload.blobFileName {
            let url = blobDirectory.appendingPathComponent(name)
            if !FileManager.default.fileExists(atPath: url.path) {
                try data.write(to: url, options: .atomic)
            }
            blobName = name
        }

        let statement = try db.prepare("""
            INSERT INTO items (kind, hash, text, blob, preview, source_app, byte_size, pinned, created_at, last_used_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, 0, ?, ?)
            """)
        try statement.bind(1, payload.kind.rawValue)
        try statement.bind(2, hash)
        try statement.bind(3, payload.textColumnValue)
        try statement.bind(4, blobName)
        try statement.bind(5, payload.preview)
        try statement.bind(6, sourceApp)
        try statement.bind(7, Int64(payload.byteSize))
        try statement.bind(8, stamp)
        try statement.bind(9, stamp)
        try statement.step()
        return .inserted(id: db.lastInsertRowID)
    }

    // MARK: - Queries

    public func item(id: Int64) throws -> ClipItem? {
        let statement = try db.prepare("SELECT \(Self.columns) FROM items WHERE id = ? LIMIT 1;")
        try statement.bind(1, id)
        guard try statement.step() else { return nil }
        return Self.mapRow(statement)
    }

    public func item(hash: String) throws -> ClipItem? {
        let statement = try db.prepare("SELECT \(Self.columns) FROM items WHERE hash = ? LIMIT 1;")
        try statement.bind(1, hash)
        guard try statement.step() else { return nil }
        return Self.mapRow(statement)
    }

    /// Newest first, pinned entries on top.
    public func recent(limit: Int = 200) throws -> [ClipItem] {
        let statement = try db.prepare("""
            SELECT \(Self.columns)
              FROM items
             ORDER BY pinned DESC, created_at DESC
             LIMIT ?;
            """)
        try statement.bind(1, Int64(limit))
        return try collect(statement)
    }

    public func search(_ query: String, limit: Int = 200) throws -> [ClipItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return try recent(limit: limit) }

        let pattern = "%" + Self.escapeLike(trimmed) + "%"
        let statement = try db.prepare("""
            SELECT \(Self.columns)
              FROM items
             WHERE preview LIKE ? ESCAPE '\\'
                OR text    LIKE ? ESCAPE '\\'
                OR source_app LIKE ? ESCAPE '\\'
             ORDER BY pinned DESC, created_at DESC
             LIMIT ?;
            """)
        try statement.bind(1, pattern)
        try statement.bind(2, pattern)
        try statement.bind(3, pattern)
        try statement.bind(4, Int64(limit))
        return try collect(statement)
    }

    public func count() throws -> Int {
        let statement = try db.prepare("SELECT COUNT(*) FROM items;")
        guard try statement.step() else { return 0 }
        return statement.int(0)
    }

    // MARK: - Mutations

    public func markUsed(id: Int64, now: Date = Date()) throws {
        let statement = try db.prepare("UPDATE items SET last_used_at = ? WHERE id = ?;")
        try statement.bind(1, now.timeIntervalSince1970)
        try statement.bind(2, id)
        try statement.step()
    }

    public func setPinned(id: Int64, pinned: Bool) throws {
        let statement = try db.prepare("UPDATE items SET pinned = ? WHERE id = ?;")
        try statement.bind(1, pinned)
        try statement.bind(2, id)
        try statement.step()
    }

    public func delete(id: Int64) throws {
        let item = try item(id: id)
        let statement = try db.prepare("DELETE FROM items WHERE id = ?;")
        try statement.bind(1, id)
        try statement.step()
        if let blob = item?.blob {
            try? FileManager.default.removeItem(at: blobDirectory.appendingPathComponent(blob))
        }
    }

    /// Deletes everything (optionally keeping pinned entries) and their blobs.
    @discardableResult
    public func deleteAll(keepPinned: Bool = false) throws -> Int {
        let blobs = try blobs(pinnedOnly: keepPinned ? false : nil)
        let sql = keepPinned ? "DELETE FROM items WHERE pinned = 0;" : "DELETE FROM items;"
        try db.execute(sql)
        for blob in blobs {
            try? FileManager.default.removeItem(at: blobDirectory.appendingPathComponent(blob))
        }
        return blobs.count
    }

    // MARK: - Retention

    /// Applies age and count limits, deleting blobs for removed rows and any
    /// orphaned blob left behind by earlier crashes.
    @discardableResult
    public func prune(policy: RetentionPolicy = .default, now: Date = Date()) throws -> Int {
        var removed = 0

        if let cutoff = policy.cutoffDate(now: now) {
            let stale = try ids(where: "pinned = 0 AND created_at < ?", bind: [.double(cutoff.timeIntervalSince1970)])
            for id in stale {
                try delete(id: id)
                removed += 1
            }
        }

        let overflowSQL = """
            SELECT id FROM items
             WHERE pinned = 0
             ORDER BY created_at DESC
             LIMIT -1 OFFSET ?;
            """
        let statement = try db.prepare(overflowSQL)
        try statement.bind(1, Int64(policy.maxItems))
        var overflow: [Int64] = []
        while try statement.step() { overflow.append(statement.int64(0)) }
        for id in overflow {
            try delete(id: id)
            removed += 1
        }

        try removeOrphanBlobs()
        return removed
    }

    /// Deletes blob files that no row references.
    @discardableResult
    public func removeOrphanBlobs() throws -> Int {
        let referenced = Set(try blobs(pinnedOnly: nil))
        let files = (try? FileManager.default.contentsOfDirectory(atPath: blobDirectory.path)) ?? []
        var removed = 0
        for file in files where file.hasSuffix(".png") && !referenced.contains(file) {
            try? FileManager.default.removeItem(at: blobDirectory.appendingPathComponent(file))
            removed += 1
        }
        return removed
    }

    public func blobURL(for item: ClipItem) -> URL? {
        guard let blob = item.blob else { return nil }
        return blobDirectory.appendingPathComponent(blob)
    }

    // MARK: - Meta

    public func metaValue(forKey key: String) throws -> String? {
        let statement = try db.prepare("SELECT value FROM meta WHERE key = ? LIMIT 1;")
        try statement.bind(1, key)
        guard try statement.step() else { return nil }
        return statement.string(0)
    }

    public func setMetaValue(_ value: String, forKey key: String) throws {
        let statement = try db.prepare("""
            INSERT INTO meta (key, value) VALUES (?, ?)
            ON CONFLICT(key) DO UPDATE SET value = excluded.value;
            """)
        try statement.bind(1, key)
        try statement.bind(2, value)
        try statement.step()
    }

    public func boolMeta(forKey key: String) throws -> Bool {
        (try metaValue(forKey: key)) == "1"
    }

    public func setBoolMeta(_ value: Bool, forKey key: String) throws {
        try setMetaValue(value ? "1" : "0", forKey: key)
    }

    // MARK: - Helpers

    private enum BindValue {
        case double(Double)
    }

    private func ids(where clause: String, bind values: [BindValue]) throws -> [Int64] {
        let statement = try db.prepare("SELECT id FROM items WHERE \(clause);")
        for (offset, value) in values.enumerated() {
            switch value {
            case let .double(number): try statement.bind(Int32(offset + 1), number)
            }
        }
        var result: [Int64] = []
        while try statement.step() { result.append(statement.int64(0)) }
        return result
    }

    /// `pinnedOnly == nil` means "all rows".
    private func blobs(pinnedOnly: Bool?) throws -> [String] {
        let sql: String
        switch pinnedOnly {
        case .some(true): sql = "SELECT blob FROM items WHERE pinned = 1 AND blob IS NOT NULL;"
        case .some(false): sql = "SELECT blob FROM items WHERE pinned = 0 AND blob IS NOT NULL;"
        case .none: sql = "SELECT blob FROM items WHERE blob IS NOT NULL;"
        }
        let statement = try db.prepare(sql)
        var result: [String] = []
        while try statement.step() {
            if let blob = statement.string(0) { result.append(blob) }
        }
        return result
    }

    private func collect(_ statement: SQLiteStatement) throws -> [ClipItem] {
        var items: [ClipItem] = []
        while try statement.step() {
            items.append(Self.mapRow(statement))
        }
        return items
    }

    private static func mapRow(_ statement: SQLiteStatement) -> ClipItem {
        ClipItem(
            id: statement.int64(0),
            kind: ClipKind(rawValue: statement.string(1) ?? "") ?? .text,
            hash: statement.string(2) ?? "",
            text: statement.string(3),
            blob: statement.string(4),
            preview: statement.string(5) ?? "",
            sourceApp: statement.string(6),
            byteSize: statement.int(7),
            isPinned: statement.bool(8),
            createdAt: Date(timeIntervalSince1970: statement.double(9)),
            lastUsedAt: Date(timeIntervalSince1970: statement.double(10))
        )
    }

    private static func escapeLike(_ value: String) -> String {
        var escaped = ""
        for character in value {
            switch character {
            case "\\", "%", "_": escaped.append("\\"); escaped.append(character)
            default: escaped.append(character)
            }
        }
        return escaped
    }
}