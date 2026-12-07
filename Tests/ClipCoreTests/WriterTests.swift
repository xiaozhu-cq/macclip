import Testing
import AppKit
@testable import ClipCore

@Suite("Clipboard write-back")
struct WriterTests {
    private func makePasteboard() -> NSPasteboard {
        NSPasteboard(name: NSPasteboard.Name("macclip-writer-\(UUID().uuidString)"))
    }

    private func textItem(_ text: String) -> ClipItem {
        ClipItem(id: 1, kind: .text, hash: "h", text: text, preview: text)
    }

    @Test("text is restored byte for byte")
    func textRoundTrip() throws {
        let pasteboard = makePasteboard()
        let original = "第一行\n第二行 — with emoji 🎉 and tabs\tend"
        let result = ClipboardWriter.write(textItem(original), imageData: nil, to: pasteboard)

        #expect(result.ok)
        #expect(pasteboard.string(forType: .string) == original)
    }

    @Test("files are restored as file URLs, missing ones are skipped")
    func filesRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory
        let existing = directory.appendingPathComponent("clip-writer-\(UUID().uuidString).txt")
        try "x".write(to: existing, atomically: true, encoding: .utf8)
        let missing = directory.appendingPathComponent("clip-writer-missing-\(UUID().uuidString).txt").path

        let text = try #require(String(
            data: try JSONEncoder().encode([existing.path, missing]),
            encoding: .utf8
        ))
        let item = ClipItem(id: 2, kind: .files, hash: "h2", text: text, preview: "file")
        let pasteboard = makePasteboard()
        let result = ClipboardWriter.write(item, imageData: nil, to: pasteboard)

        #expect(result.ok)
        #expect(result.message != nil) // one file was missing
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
        #expect(urls?.map(\.path) == [existing.path])
    }

    @Test("all-missing file set fails instead of writing an empty pasteboard")
    func filesAllMissing() {
        let text = (try? String(data: try JSONEncoder().encode(["/tmp/definitely-missing-\(UUID().uuidString)"]), encoding: .utf8)) ?? "[]"
        let item = ClipItem(id: 3, kind: .files, hash: "h3", text: text, preview: "file")
        let result = ClipboardWriter.write(item, imageData: nil, to: makePasteboard())

        #expect(!result.ok)
        #expect(result.message == "原文件已不存在")
    }

    @Test("images restore both PNG and TIFF flavours")
    func imageRoundTrip() throws {
        let rep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 3, pixelsHigh: 3,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        let png = try #require(rep.representation(using: .png, properties: [:]))

        let item = ClipItem(id: 4, kind: .image, hash: "h4", blob: "x.png", preview: "图片 3×3")
        let pasteboard = makePasteboard()
        let result = ClipboardWriter.write(item, imageData: png, to: pasteboard)

        #expect(result.ok)
        #expect(pasteboard.data(forType: .png) == png)
        #expect(pasteboard.data(forType: .tiff) != nil)
    }

    @Test("missing blob data reports an error")
    func imageMissingBlob() {
        let item = ClipItem(id: 5, kind: .image, hash: "h5", blob: nil, preview: "图片")
        let result = ClipboardWriter.write(item, imageData: nil, to: makePasteboard())

        #expect(!result.ok)
        #expect(result.message == "图片文件已丢失")
    }
}
