import Testing
import Foundation
@testable import ClipCore

@Suite("Pet geometry")
struct PetGeometryTests {
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let size = CGSize(width: 190, height: 200)

    @Test("origin inside the screen is left untouched")
    func inside() {
        let origin = PetGeometry.clamp(origin: CGPoint(x: 200, y: 300), size: size, into: screen)
        #expect(origin == CGPoint(x: 200, y: 300))
    }

    @Test("origin beyond each edge is pulled back inside")
    func clamped() {
        #expect(PetGeometry.clamp(origin: CGPoint(x: -80, y: 300), size: size, into: screen)
                == CGPoint(x: 0, y: 300))
        #expect(PetGeometry.clamp(origin: CGPoint(x: 2000, y: 300), size: size, into: screen)
                == CGPoint(x: 1250, y: 300))
        #expect(PetGeometry.clamp(origin: CGPoint(x: 200, y: -50), size: size, into: screen)
                == CGPoint(x: 200, y: 0))
        #expect(PetGeometry.clamp(origin: CGPoint(x: 200, y: 3000), size: size, into: screen)
                == CGPoint(x: 200, y: 700))
    }

    @Test("a window larger than the screen pins to the top-left")
    func oversized() {
        let huge = CGSize(width: 2000, height: 2000)
        #expect(PetGeometry.clamp(origin: CGPoint(x: 100, y: 100), size: huge, into: screen)
                == CGPoint(x: 0, y: 0))
    }

    @Test("default origin sits near the bottom-right with a margin")
    func defaultOrigin() {
        let origin = PetGeometry.defaultOrigin(size: size, in: screen, margin: 24)
        #expect(origin.x == screen.maxX - size.width - 24)
        #expect(origin.y == screen.minY + 24)
    }

    @Test("restoring a saved point keeps it inside its screen")
    func restoreInside() {
        let restored = PetGeometry.restoredOrigin(
            saved: CGPoint(x: 400, y: 400), size: size,
            screenFrames: [screen], fallbackFrame: screen
        )
        #expect(restored == CGPoint(x: 400, y: 400))
    }

    @Test("a saved point on a now-missing display falls back to the main screen")
    func restoreOffscreen() {
        let restored = PetGeometry.restoredOrigin(
            saved: CGPoint(x: 5000, y: 5000), size: size,
            screenFrames: [screen], fallbackFrame: screen
        )
        #expect(restored == PetGeometry.defaultOrigin(size: size, in: screen))
    }

    @Test("saved point partially visible on another display is clamped there")
    func restoreSecondDisplay() {
        let left = CGRect(x: -1600, y: 0, width: 1600, height: 900)
        let restored = PetGeometry.restoredOrigin(
            saved: CGPoint(x: -1550, y: 500), size: size,
            screenFrames: [screen, left], fallbackFrame: screen
        )
        #expect(restored.x >= left.minX)
        #expect(restored.x <= left.maxX - size.width)
    }
}

@Suite("Panel placement")
struct PanelPlacementTests {
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let size = CGSize(width: 460, height: 560)

    @Test("default placement is the screen centre")
    func centered() {
        let origin = PetGeometry.centeredOrigin(size: size, in: screen)
        #expect(origin.x == 490)
        #expect(origin.y == 170)
    }

    @Test("without a saved position the panel falls back to centre")
    func missingFallsBackToCentre() {
        let centre = PetGeometry.centeredOrigin(size: size, in: screen)
        let restored = PetGeometry.restore(
            saved: nil, size: size, screenFrames: [screen],
            fallbackFrame: screen, whenMissing: centre
        )
        #expect(restored == centre)
    }

    @Test("a saved position is restored instead of centring")
    func savedWins() {
        let saved = CGPoint(x: 120, y: 300)
        let restored = PetGeometry.restore(
            saved: saved, size: size, screenFrames: [screen],
            fallbackFrame: screen, whenMissing: PetGeometry.centeredOrigin(size: size, in: screen)
        )
        #expect(restored == saved)
    }

    @Test("a saved position off every screen falls back to centre")
    func offscreenFallsBackToCentre() {
        let centre = PetGeometry.centeredOrigin(size: size, in: screen)
        let restored = PetGeometry.restore(
            saved: CGPoint(x: 9999, y: 9999), size: size, screenFrames: [screen],
            fallbackFrame: screen, whenMissing: centre
        )
        #expect(restored == centre)
    }
}

@Suite("Capture announcement")
struct CaptureAnnouncementTests {
    @Test("text and image read naturally")
    func simple() {
        #expect(CaptureAnnouncement.text(kind: .text) == "已复制文本")
        #expect(CaptureAnnouncement.text(kind: .image) == "已复制图片")
    }

    @Test("files use singular and plural forms")
    func files() {
        #expect(CaptureAnnouncement.text(kind: .files, count: 1) == "已复制文件")
        #expect(CaptureAnnouncement.text(kind: .files, count: 3) == "已复制 3 个文件")
        #expect(CaptureAnnouncement.text(kind: .files, count: 0) == "已复制文件")
    }

    @Test("payload counts")
    func counts() {
        #expect(CaptureAnnouncement.count(for: .text("x")) == 1)
        #expect(CaptureAnnouncement.count(for: .files(["/a", "/b"])) == 2)
        #expect(CaptureAnnouncement.count(for: .files([])) == 1)
    }
}

@Suite("Pet size")
struct PetSizeTests {
    @Test("presets scale the body and reserve room for halo and bubble")
    func presets() {
        #expect(PetSize.small.bodyWidth == 76)
        #expect(PetSize.medium.bodyWidth == 96)
        #expect(PetSize.large.bodyWidth == 124)
        #expect(PetSize.medium.bodyHeight > PetSize.medium.bodyWidth)
    }

    @Test("window is bigger than the body so the blur is not clipped")
    func windowPadding() {
        for size in PetSize.allCases {
            let window = size.windowSize
            #expect(window.width > size.bodyWidth + 20)
            #expect(window.height > size.bodyHeight + 40)
        }
    }
}
