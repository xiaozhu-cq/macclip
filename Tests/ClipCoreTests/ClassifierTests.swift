import Testing
import AppKit
@testable import ClipCore

@Suite("Pasteboard classification")
struct ClassifierTests {
    private func makePasteboard() -> NSPasteboard {
        NSPasteboard(name: NSPasteboard.Name("macclip-tests-\(UUID().uuidString)"))
    }

    @Test("plain text is captured")
    func text() {
        let pasteboard = makePasteboard()
        pasteboard.clearContents()
        pasteboard.setString("hello clipboard", forType: .string)

        #expect(PasteboardClassifier.classify(pasteboard) == .text("hello clipboard"))
    }

    @Test("whitespace-only text is rejected as empty")
    func whitespace() {
        let pasteboard = makePasteboard()
        pasteboard.clearContents()
        pasteboard.setString("   \n\t ", forType: .string)

        let result = PasteboardClassifier.evaluate(pasteboard)
        #expect(result.payload == nil)
        #expect(result.rejection == .empty)
    }

    @Test("concealed content is never captured")
    func concealed() {
        let pasteboard = makePasteboard()
        pasteboard.clearContents()
        pasteboard.setString("super secret", forType: .string)
        pasteboard.setData(Data([1]), forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))

        let result = PasteboardClassifier.evaluate(pasteboard)
        #expect(result.payload == nil)
        #expect(result.rejection == .concealed)
    }

    @Test("transient content is never captured")
    func transient() {
        let pasteboard = makePasteboard()
        pasteboard.clearContents()
        pasteboard.setString("drag preview", forType: .string)
        pasteboard.setData(Data([1]), forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))

        #expect(PasteboardClassifier.classify(pasteboard) == nil)
    }

    @Test("file URLs win over textual representations")
    func files() {
        let pasteboard = makePasteboard()
        pasteboard.clearContents()
        pasteboard.writeObjects([NSURL(fileURLWithPath: "/tmp/macclip-b.txt"), NSURL(fileURLWithPath: "/tmp/macclip-a.txt")])

        let payload = PasteboardClassifier.classify(pasteboard)
        #expect(payload == .files(["/tmp/macclip-a.txt", "/tmp/macclip-b.txt"]))
    }

    @Test("PNG images are captured with their pixel size")
    func image() throws {
        let pasteboard = makePasteboard()
        pasteboard.clearContents()
        let png = try makePNG(width: 4, height: 6)
        pasteboard.setData(png, forType: .png)

        let payload = PasteboardClassifier.classify(pasteboard)
        guard case let .image(image)? = payload else {
            Issue.record("expected image payload, got \(String(describing: payload))")
            return
        }
        #expect(image.width == 4)
        #expect(image.height == 6)
        #expect(!image.pngData.isEmpty)
    }

    @Test("unsupported content yields a rejection but no payload")
    func unsupported() {
        let pasteboard = makePasteboard()
        pasteboard.clearContents()
        pasteboard.setData(Data([0xDE, 0xAD]), forType: NSPasteboard.PasteboardType("com.example.custom"))

        let result = PasteboardClassifier.evaluate(pasteboard)
        #expect(result.payload == nil)
        #expect(result.rejection == .unsupported)
    }

    private func makePNG(width: Int, height: Int) throws -> Data {
        let rep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))
        return try #require(rep.representation(using: .png, properties: [:]))
    }
}

@Suite("Pasteboard watcher")
struct WatcherTests {
    private func makePasteboard() -> NSPasteboard {
        NSPasteboard(name: NSPasteboard.Name("macclip-watch-\(UUID().uuidString)"))
    }

    @Test("a change emits exactly one capture")
    func capturesChange() {
        let pasteboard = makePasteboard()
        let watcher = PasteboardWatcher(pasteboard: pasteboard)
        var captured: [ClipPayload] = []
        watcher.onCapture = { payload, _ in captured.append(payload) }

        pasteboard.clearContents()
        pasteboard.setString("first", forType: .string)
        watcher.poll()
        watcher.poll()

        #expect(captured == [.text("first")])
    }

    @Test("our own write is suppressed")
    func suppressesOwnWrite() {
        let pasteboard = makePasteboard()
        let watcher = PasteboardWatcher(pasteboard: pasteboard)
        var captured: [ClipPayload] = []
        watcher.onCapture = { payload, _ in captured.append(payload) }

        pasteboard.clearContents()
        pasteboard.setString("restored by us", forType: .string)
        watcher.suppress(changeCount: pasteboard.changeCount)
        watcher.poll()

        #expect(captured.isEmpty)
    }

    @Test("paused watcher stays silent but resumes")
    func pause() {
        let pasteboard = makePasteboard()
        let watcher = PasteboardWatcher(pasteboard: pasteboard)
        var captured: [ClipPayload] = []
        watcher.onCapture = { payload, _ in captured.append(payload) }

        watcher.isPaused = true
        pasteboard.clearContents()
        pasteboard.setString("while paused", forType: .string)
        watcher.poll()
        #expect(captured.isEmpty)

        watcher.isPaused = false
        pasteboard.clearContents()
        pasteboard.setString("after resume", forType: .string)
        watcher.poll()
        #expect(captured == [.text("after resume")])
    }

    @Test("concealed changes report a rejection")
    func rejectionReported() {
        let pasteboard = makePasteboard()
        let watcher = PasteboardWatcher(pasteboard: pasteboard)
        var rejections: [PasteboardClassifier.Rejection] = []
        watcher.onSkipped = { rejections.append($0) }

        pasteboard.clearContents()
        pasteboard.setString("secret", forType: .string)
        pasteboard.setData(Data([1]), forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        watcher.poll()

        #expect(rejections == [.concealed])
    }
}