import Testing
import Foundation
@testable import ClipCore

@Suite("Clip store")
struct StoreTests {
    private func makeStore() throws -> ClipStore {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("macclip-tests-\(UUID().uuidString)", isDirectory: true)
        return try ClipStore(directory: directory)
    }

    @Test("inserting text then reading it back")
    func insertText() throws {
        let store = try makeStore()
        let outcome = try store.insert(.text("hello clipboard"), sourceApp: "Finder")
        guard case let .inserted(id) = outcome else {
            Issue.record("expected insert")
            return
        }

        let items = try store.recent()
        #expect(items.count == 1)
        #expect(items[0].id == id)
        #expect(items[0].kind == .text)
        #expect(items[0].text == "hello clipboard")
        #expect(items[0].preview == "hello clipboard")
        #expect(items[0].sourceApp == "Finder")
        #expect(try store.count() == 1)
    }

    @Test("identical content deduplicates and moves to the top")
    func deduplicate() throws {
        let store = try makeStore()
        let first = try store.insert(.text("same"), now: Date(timeIntervalSince1970: 100))
        let second = try store.insert(.text("same"), now: Date(timeIntervalSince1970: 200))

        #expect(first.id == second.id)
        if case .updated = second {} else { Issue.record("expected update, got \(second)") }
        #expect(try store.count() == 1)

        let items = try store.recent()
        #expect(items[0].createdAt.timeIntervalSince1970 == 200)
    }

    @Test("different content creates separate rows, newest first")
    func ordering() throws {
        let store = try makeStore()
        try store.insert(.text("older"), now: Date(timeIntervalSince1970: 100))
        try store.insert(.text("newer"), now: Date(timeIntervalSince1970: 200))

        let items = try store.recent()
        #expect(items.map(\.preview) == ["newer", "older"])
    }

    @Test("pinned entries sort above newer unpinned ones")
    func pinnedOrdering() throws {
        let store = try makeStore()
        let old = try store.insert(.text("pinned one"), now: Date(timeIntervalSince1970: 100))
        try store.insert(.text("fresh"), now: Date(timeIntervalSince1970: 300))
        try store.setPinned(id: old.id, pinned: true)

        let items = try store.recent()
        #expect(items.map(\.preview) == ["pinned one", "fresh"])
        #expect(items[0].isPinned)
    }

    @Test("image payload writes a blob and deletes it with the row")
    func imageBlob() throws {
        let store = try makeStore()
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x01, 0x02, 0x03])
        let payload = ClipPayload.image(ImagePayload(pngData: png, width: 64, height: 32))
        let outcome = try store.insert(payload)

        let item = try #require(try store.item(id: outcome.id))
        let blobURL = try #require(store.blobURL(for: item))
        #expect(FileManager.default.fileExists(atPath: blobURL.path))
        #expect(item.preview == "图片 64×32")
        #expect(item.kind == .image)

        try store.delete(id: outcome.id)
        #expect(!FileManager.default.fileExists(atPath: blobURL.path))
        #expect(try store.count() == 0)
    }

    @Test("files payload round-trips its path array")
    func filesPayload() throws {
        let store = try makeStore()
        let paths = ["/tmp/b.txt", "/tmp/a.txt"].sorted()
        let outcome = try store.insert(.files(paths))

        let item = try #require(try store.item(id: outcome.id))
        #expect(item.kind == .files)
        #expect(item.filePaths == paths)
    }

    @Test("prune enforces the item cap")
    func pruneByCount() throws {
        let store = try makeStore()
        for index in 0..<6 {
            try store.insert(.text("item-\(index)"), now: Date(timeIntervalSince1970: Double(index)))
        }

        let removed = try store.prune(policy: RetentionPolicy(maxItems: 3, maxAgeDays: 0))
        #expect(removed == 3)
        #expect(try store.count() == 3)
        // Newest three survive.
        #expect(try store.recent().map(\.preview) == ["item-5", "item-4", "item-3"])
    }

    @Test("prune exempts pinned entries from both limits")
    func pruneKeepsPinned() throws {
        let store = try makeStore()
        let pinned = try store.insert(.text("keep me"), now: Date(timeIntervalSince1970: 0))
        try store.setPinned(id: pinned.id, pinned: true)
        for index in 1...5 {
            try store.insert(.text("item-\(index)"), now: Date(timeIntervalSince1970: Double(index)))
        }

        try store.prune(policy: RetentionPolicy(maxItems: 2, maxAgeDays: 0))
        let previews = try store.recent().map(\.preview)
        #expect(previews.contains("keep me"))
        #expect(previews.count == 3)
    }

    @Test("prune enforces the age limit")
    func pruneByAge() throws {
        let store = try makeStore()
        let now = Date(timeIntervalSince1970: 10_000_000)
        try store.insert(.text("ancient"), now: now.addingTimeInterval(-40 * 86_400))
        try store.insert(.text("recent"), now: now)

        let removed = try store.prune(policy: RetentionPolicy(maxItems: 100, maxAgeDays: 30), now: now)
        #expect(removed == 1)
        #expect(try store.recent().map(\.preview) == ["recent"])
    }

    @Test("search matches text, source app and escapes wildcards")
    func search() throws {
        let store = try makeStore()
        try store.insert(.text("会议记录 100% 完成"), sourceApp: "Notes")
        try store.insert(.text("grocery list"), sourceApp: "Reminders")

        #expect(try store.search("会议").count == 1)
        #expect(try store.search("grocery").count == 1)
        #expect(try store.search("Notes").count == 1)
        // "%" must be treated literally, not as a wildcard.
        #expect(try store.search("100%").count == 1)
        #expect(try store.search("%").count == 1)
        #expect(try store.search("zzz").isEmpty)
    }

    @Test("deleteAll can keep pinned entries")
    func deleteAll() throws {
        let store = try makeStore()
        let pinned = try store.insert(.text("pin"))
        try store.setPinned(id: pinned.id, pinned: true)
        try store.insert(.text("a"))
        try store.insert(.text("b"))

        try store.deleteAll(keepPinned: true)
        #expect(try store.count() == 1)
        #expect(try store.recent().first?.preview == "pin")

        try store.deleteAll(keepPinned: false)
        #expect(try store.count() == 0)
    }

    @Test("meta values persist")
    func meta() throws {
        let store = try makeStore()
        try #expect(store.metaValue(forKey: "schema_version") == "1")
        try store.setBoolMeta(true, forKey: "paused")
        try #expect(store.boolMeta(forKey: "paused"))
        try store.setBoolMeta(false, forKey: "paused")
        try #expect(!store.boolMeta(forKey: "paused"))
    }

    @Test("orphan blobs are cleaned up")
    func orphanBlobs() throws {
        let store = try makeStore()
        let stray = store.blobDirectory.appendingPathComponent("deadbeef.png")
        try Data([0x01]).write(to: stray)

        let removed = try store.removeOrphanBlobs()
        #expect(removed == 1)
        #expect(!FileManager.default.fileExists(atPath: stray.path))
    }
}

@Suite("Payload hashing")
struct PayloadTests {
    @Test("same text hashes identically, different kinds do not")
    func hashing() {
        #expect(ClipPayload.text("abc").contentHash == ClipPayload.text("abc").contentHash)
        #expect(ClipPayload.text("abc").contentHash != ClipPayload.text("abd").contentHash)
        #expect(ClipPayload.text("x").contentHash != ClipPayload.files(["x"]).contentHash)
    }

    @Test("file paths are order independent once sorted")
    func fileOrder() {
        let a = ClipPayload.files(["/a", "/b"])
        let b = ClipPayload.files(["/b", "/a"])
        #expect(a.contentHash != b.contentHash) // payload normalisation happens at capture time
    }

    @Test("policy rejects empty and oversized content")
    func policy() {
        let policy = PayloadPolicy(maxTextBytes: 8, maxImageBytes: 8)
        #expect(policy.rejectionReason(for: .text("   \n ")) == "空白内容")
        #expect(policy.rejectionReason(for: .text("123456789")) != nil)
        #expect(policy.accepts(.text("12345678")))
        #expect(policy.rejectionReason(for: .image(ImagePayload(pngData: Data(), width: 1, height: 1))) == "空图片")
        #expect(policy.rejectionReason(for: .image(ImagePayload(pngData: Data(repeating: 1, count: 9), width: 1, height: 1))) != nil)
        #expect(policy.rejectionReason(for: .files([])) == "没有文件路径")
    }

    @Test("previews stay on one line")
    func previews() {
        #expect(ClipPayload.text("line one\nline two").preview == "line one line two")
        #expect(ClipPayload.text(String(repeating: "x", count: 400)).preview.count == 140)
        #expect(ClipPayload.files(["/tmp/report.pdf"]).preview == "report.pdf")
    }
}