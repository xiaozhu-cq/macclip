import AppKit
import SwiftUI

/// Transparent handle that drags its window with AppKit's **native** window-drag
/// session (`NSWindow.performDrag(with:)`).
///
/// Gesture-driven window movement has to re-derive positions every frame, which
/// can feed back into itself and jitter. The native session moves the window at
/// the system level, so it is perfectly smooth by construction.
struct WindowDragHandle: NSViewRepresentable {
    var onDragEnded: () -> Void

    func makeNSView(context: Context) -> DragHandleView {
        let view = DragHandleView()
        view.onDragEnded = onDragEnded
        return view
    }

    func updateNSView(_ nsView: DragHandleView, context: Context) {
        nsView.onDragEnded = onDragEnded
    }

    final class DragHandleView: NSView {
        var onDragEnded: (() -> Void)?

        override func mouseDown(with event: NSEvent) {
            let before = window?.frame.origin
            window?.performDrag(with: event)
            if window?.frame.origin != before {
                onDragEnded?()
            }
        }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .openHand)
        }
    }
}
