import AppKit

/// A borderless floating panel that can become key so the search field and list
/// shortcuts receive keystrokes.
///
/// Note: it is deliberately **not** `.nonactivatingPanel`. That style prevents
/// the app from activating, which also stops key events (and therefore Esc) from
/// reaching the panel.
final class ClipPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            // A titled panel would add ~32pt of titlebar above the SwiftUI
            // content; borderless keeps the glass panel exactly content-sized.
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .floating
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = false
        animationBehavior = .utilityWindow
        // Clicking another app dismisses the panel: the escape hatch when the
        // keyboard is elsewhere.
        hidesOnDeactivate = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}