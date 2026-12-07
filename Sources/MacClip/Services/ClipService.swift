import Foundation
import Observation
import AppKit
import ClipCore

/// Main-actor façade over the capture pipeline: publishes UI state and forwards
/// all storage work to `ClipEngine` (which owns the SQLite store).
@MainActor
@Observable
final class ClipService {
    static let shared = ClipService()

    private(set) var items: [ClipItem] = []
    private(set) var totalCount: Int = 0
    private(set) var lastRejection: String?
    private(set) var errorMessage: String?
    private(set) var isRunning = false
    private(set) var isAvailable = false

    var searchText: String = "" {
        didSet { if searchText != oldValue { reload() } }
    }

    var isPaused: Bool = false {
        didSet {
            watcher.isPaused = isPaused
            if !isPaused { watcher.markCurrent() }
            engine?.setPaused(isPaused)
        }
    }

    var retention: RetentionPolicy = .default {
        didSet {
            Preferences.maxItems = retention.maxItems
            Preferences.maxAgeDays = retention.maxAgeDays
            engine?.prune(retention: retention, query: currentQuery) { [weak self] snapshot in
                self?.apply(snapshot)
            }
        }
    }

    private let engine: ClipEngine?
    private let watcher = PasteboardWatcher()
    private let policy = PayloadPolicy.default

    private var currentQuery: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private init() {
        do {
            let store = try ClipStore()
            self.engine = ClipEngine(store: store)
            self.isAvailable = true
            self.isPaused = (try? store.boolMeta(forKey: "paused")) ?? false
            self.retention = Preferences.retention
        } catch {
            self.engine = nil
            self.isAvailable = false
            self.errorMessage = "无法打开历史数据库：\(error.localizedDescription)"
        }
    }

    // MARK: - Lifecycle

    func start() {
        guard let engine, !isRunning else { return }
        isRunning = true

        watcher.isPaused = isPaused
        watcher.onCapture = { [weak self] payload, source in
            self?.handle(payload, source: source)
        }
        watcher.onSkipped = { [weak self] rejection in
            self?.lastRejection = rejection.rawValue
        }
        watcher.start()

        let retention = self.retention
        engine.prune(retention: retention, query: currentQuery) { [weak self] snapshot in
            self?.apply(snapshot)
        }
    }

    // MARK: - Capture

    private func handle(_ payload: ClipPayload, source: String?) {
        guard let engine else { return }

        if let reason = policy.rejectionReason(for: payload) {
            lastRejection = reason
            return
        }
        lastRejection = nil

        let kind = payload.kind
        let count = CaptureAnnouncement.count(for: payload)
        engine.insert(payload, sourceApp: source, retention: retention, query: currentQuery) { [weak self] snapshot, failure in
            guard let self else { return }
            self.apply(snapshot)
            if let failure {
                self.errorMessage = failure
            } else {
                NotificationCenter.default.post(
                    name: .macClipDidCapture,
                    object: nil,
                    userInfo: [
                        CaptureNotificationKey.kind: kind,
                        CaptureNotificationKey.count: count,
                    ]
                )
            }
        }
    }

    // MARK: - Queries

    func reload() {
        guard let engine else { return }
        engine.load(query: currentQuery) { [weak self] snapshot in
            self?.apply(snapshot)
        }
    }

    private func apply(_ snapshot: ClipEngine.Snapshot) {
        items = snapshot.items
        totalCount = snapshot.count
    }

    // MARK: - Mutations

    func togglePin(_ item: ClipItem) {
        engine?.togglePin(id: item.id, query: currentQuery) { [weak self] snapshot in
            self?.apply(snapshot)
        }
    }

    func delete(_ item: ClipItem) {
        engine?.delete(id: item.id, query: currentQuery) { [weak self] snapshot in
            self?.apply(snapshot)
        }
    }

    func clearAll(keepPinned: Bool = true) {
        engine?.clearAll(keepPinned: keepPinned, query: currentQuery) { [weak self] snapshot in
            self?.apply(snapshot)
        }
    }

    func markUsed(_ item: ClipItem) {
        engine?.markUsed(id: item.id)
    }

    // MARK: - Pasteboard helpers

    func blobURL(for item: ClipItem) -> URL? {
        guard let engine, let blob = item.blob else { return nil }
        return engine.blobDirectory.appendingPathComponent(blob)
    }

    /// PNG bytes for an image row, read from the blob directory.
    func imageData(for item: ClipItem) -> Data? {
        guard let url = blobURL(for: item) else { return nil }
        return try? Data(contentsOf: url)
    }

    /// Marks the current pasteboard change as ours so it is not captured again.
    func suppressPasteboard() {
        watcher.suppress(changeCount: NSPasteboard.general.changeCount)
    }

    // MARK: - Presentation

    func countDescription() -> String {
        currentQuery.isEmpty ? "\(totalCount) 条" : "\(items.count) / \(totalCount) 条"
    }
}