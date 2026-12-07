import Foundation
import CryptoKit

public struct ImagePayload: Sendable, Equatable {
    public var pngData: Data
    public var width: Int
    public var height: Int

    public init(pngData: Data, width: Int, height: Int) {
        self.pngData = pngData
        self.width = width
        self.height = height
    }
}

/// One capture read from the pasteboard, normalised into the three kinds the
/// app supports. Everything the store needs (hash, preview, sizes) derives here
/// so the classification rules stay testable without touching AppKit storage.
public enum ClipPayload: Sendable, Equatable {
    case text(String)
    case image(ImagePayload)
    /// Absolute paths, already sorted and de-duplicated.
    case files([String])

    public var kind: ClipKind {
        switch self {
        case .text: return .text
        case .image: return .image
        case .files: return .files
        }
    }

    public var byteSize: Int {
        switch self {
        case let .text(value):
            return value.utf8.count
        case let .image(payload):
            return payload.pngData.count
        case let .files(paths):
            return paths.reduce(0) { $0 + $1.utf8.count }
        }
    }

    /// Stable identity of the content: same content copied twice maps to one row.
    public var contentHash: String {
        var data = Data()
        switch self {
        case let .text(value):
            data.append(contentsOf: Array("text\u{0}".utf8))
            data.append(contentsOf: Array(value.utf8))
        case let .image(payload):
            data.append(contentsOf: Array("image\u{0}".utf8))
            data.append(payload.pngData)
        case let .files(paths):
            data.append(contentsOf: Array("files\u{0}".utf8))
            data.append(contentsOf: Array(paths.joined(separator: "\n").utf8))
        }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    public var preview: String {
        switch self {
        case let .text(value):
            let collapsed = value
                .split(whereSeparator: { $0.isWhitespace })
                .joined(separator: " ")
            return String(collapsed.prefix(140))
        case let .image(payload):
            return "图片 \(payload.width)×\(payload.height)"
        case let .files(paths):
            let names = paths.map { URL(fileURLWithPath: $0).lastPathComponent }
            let joined = names.joined(separator: ", ")
            return paths.count == 1 ? joined : "\(paths.count) 个文件：\(joined)"
        }
    }

    /// Value stored in the `text` column.
    public var textColumnValue: String? {
        switch self {
        case let .text(value):
            return value
        case .image:
            return nil
        case let .files(paths):
            guard let data = try? JSONEncoder().encode(paths) else { return nil }
            return String(data: data, encoding: .utf8)
        }
    }

    public var blobFileName: String? {
        switch self {
        case .image:
            return "\(contentHash).png"
        default:
            return nil
        }
    }

    public var blobData: Data? {
        switch self {
        case let .image(payload):
            return payload.pngData
        default:
            return nil
        }
    }
}

/// Hard limits on what gets captured; anything larger is dropped with a reason
/// instead of silently bloating the database.
public struct PayloadPolicy: Sendable, Equatable {
    public var maxTextBytes: Int
    public var maxImageBytes: Int

    public init(maxTextBytes: Int = 512 * 1024, maxImageBytes: Int = 20 * 1024 * 1024) {
        self.maxTextBytes = maxTextBytes
        self.maxImageBytes = maxImageBytes
    }

    public static let `default` = PayloadPolicy()

    public func rejectionReason(for payload: ClipPayload) -> String? {
        switch payload {
        case let .text(value):
            if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return "空白内容"
            }
            if value.utf8.count > maxTextBytes {
                return "文本过大（上限 \(maxTextBytes / 1024) KB）"
            }
            return nil
        case let .image(payload):
            if payload.pngData.isEmpty {
                return "空图片"
            }
            if payload.pngData.count > maxImageBytes {
                return "图片过大（上限 \(maxImageBytes / 1024 / 1024) MB）"
            }
            return nil
        case let .files(paths):
            if paths.isEmpty { return "没有文件路径" }
            return nil
        }
    }

    public func accepts(_ payload: ClipPayload) -> Bool {
        rejectionReason(for: payload) == nil
    }
}