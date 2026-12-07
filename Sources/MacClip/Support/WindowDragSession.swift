import AppKit
import ClipCore

/// Tracks one window drag using absolute pointer positions.
///
/// Captures the window origin and the pointer once, then derives the new origin
/// from the pointer's absolute delta. Re-deriving the delta from the window's own
/// moving coordinate space is what made dragging jitter.
@MainActor
struct WindowDragSession {
    private(set) var isActive = false
    private(set) var clampFrame: CGRect = .zero
    private var startOrigin: CGPoint = .zero
    private var startMouse: CGPoint = .zero

    /// `clampFrame` is captured once at drag start so the allowed region cannot
    /// flip between screens mid-drag (another source of jumping).
    mutating func begin(origin: CGPoint, clampFrame: CGRect) {
        startOrigin = origin
        self.clampFrame = clampFrame
        startMouse = NSEvent.mouseLocation
        isActive = true
    }

    /// `nil` when the drag has not started yet.
    func targetOrigin() -> CGPoint? {
        guard isActive else { return nil }
        return DragGeometry.movedOrigin(
            startOrigin: startOrigin,
            startMouse: startMouse,
            currentMouse: NSEvent.mouseLocation
        )
    }

    /// Distance the pointer has travelled since the drag began — used to tell a
    /// click apart from a drag without relying on moving-space translations.
    func travel() -> CGFloat {
        guard isActive else { return 0 }
        let now = NSEvent.mouseLocation
        return hypot(now.x - startMouse.x, now.y - startMouse.y)
    }

    mutating func end() {
        isActive = false
    }
}
