import Foundation

/// Copy shown in the pet's speech bubble when something new lands in history.
public enum CaptureAnnouncement {
    public static func text(kind: ClipKind, count: Int = 1) -> String {
        switch kind {
        case .text:
            return "已复制文本"
        case .image:
            return "已复制图片"
        case .files:
            let safeCount = max(1, count)
            return safeCount == 1 ? "已复制文件" : "已复制 \(safeCount) 个文件"
        }
    }

    /// Number of items a payload represents (a single file counts as one).
    public static func count(for payload: ClipPayload) -> Int {
        switch payload {
        case .text, .image:
            return 1
        case let .files(paths):
            return max(1, paths.count)
        }
    }
}

public extension Notification.Name {
    /// Posted after a capture was written to history; the pet uses it to pop a bubble.
    static let macClipDidCapture = Notification.Name("MacClipDidCapture")
}

public enum CaptureNotificationKey {
    public static let kind = "kind"
    public static let count = "count"
}
