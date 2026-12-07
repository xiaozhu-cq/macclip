import Foundation

public enum ClipKind: String, Sendable, CaseIterable, Codable {
    case text
    case image
    case files

    public var title: String {
        switch self {
        case .text: return "文本"
        case .image: return "图片"
        case .files: return "文件"
        }
    }

    public var symbolName: String {
        switch self {
        case .text: return "text.alignleft"
        case .image: return "photo"
        case .files: return "doc"
        }
    }
}

public struct ClipItem: Identifiable, Hashable, Sendable {
    public var id: Int64
    public var kind: ClipKind
    public var hash: String
    /// Text content for `.text`; a JSON array of absolute paths for `.files`.
    public var text: String?
    /// Blob file name for `.image`, relative to the store's blob directory.
    public var blob: String?
    public var preview: String
    public var sourceApp: String?
    public var byteSize: Int
    public var isPinned: Bool
    public var createdAt: Date
    public var lastUsedAt: Date

    public init(
        id: Int64,
        kind: ClipKind,
        hash: String,
        text: String? = nil,
        blob: String? = nil,
        preview: String = "",
        sourceApp: String? = nil,
        byteSize: Int = 0,
        isPinned: Bool = false,
        createdAt: Date = Date(),
        lastUsedAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.hash = hash
        self.text = text
        self.blob = blob
        self.preview = preview
        self.sourceApp = sourceApp
        self.byteSize = byteSize
        self.isPinned = isPinned
        self.createdAt = createdAt
        self.lastUsedAt = lastUsedAt
    }

    /// Absolute paths for `.files` items.
    public var filePaths: [String] {
        guard kind == .files, let text, let data = text.data(using: .utf8) else { return [] }
        return (try? JSONDecoder().decode([String].self, from: data)) ?? []
    }

    public var isEmptyContent: Bool {
        switch kind {
        case .text: return (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .image: return blob == nil
        case .files: return filePaths.isEmpty
        }
    }
}