import Foundation
import ClipCore

/// Owns the SQLite store and the one serial queue that touches it. The main
/// actor never blocks on disk I/O: it asks for work and receives results in a
/// `@MainActor` callback.
final class ClipEngine: @unchecked Sendable {
    struct Snapshot: Sendable {
        var items: [ClipItem]
        var count: Int
    }

    private let store: ClipStore
    private let queue = DispatchQueue(label: "com.local.macclip.store", qos: .utility)

    init(store: ClipStore) {
        self.store = store
    }

    var blobDirectory: URL { store.blobDirectory }

    // MARK: - Reads

    func load(query: String, limit: Int = 200, completion: @MainActor @escaping (Snapshot) -> Void) {
        queue.async { [self] in
            let snapshot = read(query: query, limit: limit)
            Task { @MainActor in completion(snapshot) }
        }
    }

    // MARK: - Writes

    func insert(_ payload: ClipPayload, sourceApp: String?, retention: RetentionPolicy, query: String, limit: Int = 200, completion: @MainActor @escaping (Snapshot, String?) -> Void) {
        queue.async { [self] in
            var failure: String?
            do {
                try store.insert(payload, sourceApp: sourceApp)
                _ = try store.prune(policy: retention)
            } catch {
                failure = "记录失败：\(error.localizedDescription)"
            }
            let snapshot = read(query: query, limit: limit)
            Task { @MainActor in completion(snapshot, failure) }
        }
    }

    func togglePin(id: Int64, query: String, limit: Int = 200, completion: @MainActor @escaping (Snapshot) -> Void) {
        queue.async { [self] in
            let current = try? store.item(id: id)
            try? store.setPinned(id: id, pinned: !(current?.isPinned ?? false))
            let snapshot = read(query: query, limit: limit)
            Task { @MainActor in completion(snapshot) }
        }
    }

    func delete(id: Int64, query: String, limit: Int = 200, completion: @MainActor @escaping (Snapshot) -> Void) {
        queue.async { [self] in
            try? store.delete(id: id)
            let snapshot = read(query: query, limit: limit)
            Task { @MainActor in completion(snapshot) }
        }
    }

    func clearAll(keepPinned: Bool, query: String, limit: Int = 200, completion: @MainActor @escaping (Snapshot) -> Void) {
        queue.async { [self] in
            _ = try? store.deleteAll(keepPinned: keepPinned)
            let snapshot = read(query: query, limit: limit)
            Task { @MainActor in completion(snapshot) }
        }
    }

    func prune(retention: RetentionPolicy, query: String = "", limit: Int = 200, completion: @MainActor @escaping (Snapshot) -> Void) {
        queue.async { [self] in
            _ = try? store.prune(policy: retention)
            let snapshot = read(query: query, limit: limit)
            Task { @MainActor in completion(snapshot) }
        }
    }

    func markUsed(id: Int64) {
        queue.async { [self] in
            try? store.markUsed(id: id)
        }
    }

    func setPaused(_ paused: Bool) {
        queue.async { [self] in
            try? store.setBoolMeta(paused, forKey: "paused")
        }
    }

    // MARK: - Helpers

    private func read(query: String, limit: Int) -> Snapshot {
        let items = (try? (query.isEmpty
            ? store.recent(limit: limit)
            : store.search(query, limit: limit))) ?? []
        let count = (try? store.count()) ?? 0
        return Snapshot(items: items, count: count)
    }
}
