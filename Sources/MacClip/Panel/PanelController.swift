import AppKit
import SwiftUI
import ClipCore

/// Owns the floating panel: positioning near the pointer, key-window handling,
/// keyboard routing and returning focus to whichever app was frontmost before.
@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    static let shared = PanelController()

    private(set) var panel: ClipPanel?
    private var previousApp: NSRunningApplication?
    private var keyMonitor: Any?

    var isVisible: Bool { panel?.isVisible ?? false }

    private override init() {
        super.init()
    }

    func toggle() {
        if isVisible {
            hide()
        } else {
            show()
        }
    }

    func show() {
        let panel = ensurePanel()
        capturePreviousApp()
        PasteCoordinator.shared.refreshPermission()

        PanelModel.shared.reset()
        ClipService.shared.searchText = ""
        // Refresh from disk: history may have changed (CLI, other windows).
        ClipService.shared.reload()

        position(panel)
        // Activate first: a key event (Esc, arrows, typing) only reaches the
        // panel once this app is active.
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    /// Closes the panel and optionally hands focus back to the previous app.
    @discardableResult
    func hide(restoreFocus: Bool = true) -> NSRunningApplication? {
        guard let panel else { return nil }
        panel.orderOut(nil)
        let previous = previousApp
        previousApp = nil
        if restoreFocus {
            previous?.activate()
        }
        return previous
    }

    // MARK: - Window delegate

    /// Clicking another app (or anything else taking key focus) dismisses the
    /// panel, so it can never get stuck on screen.
    func windowDidResignKey(_ notification: Notification) {
        guard isVisible else { return }
        hide(restoreFocus: false)
    }

    // MARK: - Setup

    private func ensurePanel() -> ClipPanel {
        if let panel { return panel }

        let panel = ClipPanel(contentRect: NSRect(x: 0, y: 0, width: 460, height: 560))

        // Round the hosting layer as well: SwiftUI's `clipShape` does not always
        // clip NSView-backed children (the vibrancy view), which otherwise leaves
        // square corners on an otherwise rounded glass panel.
        let hosting = NSHostingView(rootView: PanelView())
        hosting.wantsLayer = true
        hosting.layer?.cornerRadius = DesignTokens.panelCorner
        hosting.layer?.cornerCurve = .continuous
        hosting.layer?.masksToBounds = true
        panel.contentView = hosting
        panel.delegate = self
        self.panel = panel
        installKeyMonitor()
        return panel
    }

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isVisible else { return event }
            return self.handleKey(event) ? nil : event
        }
    }

    /// Lets the `--paste-first` debug hook pretend the user came from `app`,
    /// so the synthesized ⌘V has a real target instead of hitting ourselves.
    func setPreviousApp(_ app: NSRunningApplication?) {
        previousApp = app
    }

    private func capturePreviousApp() {
        guard let front = NSWorkspace.shared.frontmostApplication,
              front.bundleIdentifier != Bundle.main.bundleIdentifier else { return }
        previousApp = front
    }

    // MARK: - Keyboard

    /// Returns `true` when the event was consumed by the panel.
    func handleKey(_ event: NSEvent) -> Bool {
        // Esc always closes, even with an empty list.
        if event.keyCode == 53 {
            hide()
            return true
        }

        let items = PanelModel.shared.filtered(ClipService.shared.items)
        guard !items.isEmpty else { return false }

        PanelModel.shared.sync(with: items)
        let index = PanelModel.shared.index(in: items) ?? 0
        let command = event.modifierFlags.contains(.command)

        switch event.keyCode {
        case 126: // ↑
            PanelModel.shared.move(by: -1, in: items)
            return true
        case 125: // ↓
            PanelModel.shared.move(by: 1, in: items)
            return true
        case 36, 76: // Return / Enter
            guard items.indices.contains(index) else { return true }
            if command {
                PasteCoordinator.shared.copyOnly(items[index])
            } else {
                PasteCoordinator.shared.paste(items[index])
            }
            return true
        case 51: // Backspace
            guard command, items.indices.contains(index) else { return false }
            ClipService.shared.delete(items[index])
            return true
        default:
            break
        }

        if command, let characters = event.charactersIgnoringModifiers {
            if characters == "p", items.indices.contains(index) {
                ClipService.shared.togglePin(items[index])
                return true
            }
            if let number = Int(characters), (1...9).contains(number) {
                let target = number - 1
                if items.indices.contains(target) {
                    PasteCoordinator.shared.paste(items[target])
                }
                return true
            }
        }

        return false
    }

    // MARK: - Positioning

    /// Places the panel near the pointer, clamped to the screen that contains it.
    private func position(_ panel: ClipPanel) {
        let pointer = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(pointer) } ?? NSScreen.main
        let size = panel.frame.size

        var origin = CGPoint(x: pointer.x - size.width / 2, y: pointer.y - size.height - 12)

        if let visible = screen?.visibleFrame {
            let margin: CGFloat = 8
            origin.x = min(max(visible.minX + margin, origin.x), visible.maxX - size.width - margin)
            if origin.y < visible.minY + margin {
                origin.y = min(pointer.y + 12, visible.maxY - size.height - margin)
            }
            origin.y = max(origin.y, visible.minY + margin)
        }

        panel.setFrameOrigin(origin)
    }
}