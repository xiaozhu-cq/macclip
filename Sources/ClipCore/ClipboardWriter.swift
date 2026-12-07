import AppKit

/// Rebuilds a pasteboard from a history row. Parameterised on the pasteboard so
/// the fidelity rules can be unit tested against a private pasteboard.
public enum ClipboardWriter {
    public struct Result {
        public var ok: Bool
        public var message: String?

        public init(ok: Bool, message: String?) {
            self.ok = ok
            self.message = message
        }
    }

    public static func write(_ item: ClipItem, imageData: Data?, to pasteboard: NSPasteboard = .general) -> Result {

        switch item.kind {
        case .text:
            guard let text = item.text else {
                return Result(ok: false, message: "这条记录没有正文")
            }
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            return Result(ok: true, message: nil)

        case .image:
            guard let imageData else {
                return Result(ok: false, message: "图片文件已丢失")
            }
            pasteboard.clearContents()
            guard pasteboard.setData(imageData, forType: .png) else {
                return Result(ok: false, message: "写入图片失败")
            }
            if let rep = NSBitmapImageRep(data: imageData),
               let tiff = rep.representation(using: .tiff, properties: [:]) {
                pasteboard.setData(tiff, forType: .tiff)
            }
            return Result(ok: true, message: nil)

        case .files:
            let urls = item.filePaths.map { URL(fileURLWithPath: $0) }
            let existing = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
            guard !existing.isEmpty else {
                return Result(ok: false, message: "原文件已不存在")
            }
            pasteboard.clearContents()
            let ok = pasteboard.writeObjects(existing.map { $0 as NSURL })
            let missing = urls.count - existing.count
            let message = missing > 0 ? "\(missing) 个文件已不存在，仅复制其余" : nil
            return Result(ok: ok, message: message)
        }
    }
}