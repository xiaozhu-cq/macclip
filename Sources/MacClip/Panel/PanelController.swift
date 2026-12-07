import AppKit
import SwiftUI
import ClipCore

/// Owns the floating panel: positioning near the pointer, key-window handling,
/// keyboard routing and returning focus to whichever app was frontmost before.
@MainActor
final class PanelController {
    static let shared = PanelController()

    private(set) var panel: ClipPanel?
    private var previousApp: NSRunningApplication?
    private var keyMonitor: Any?

    var isVisible: Bool { panel?.isVisible ?? false }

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

        PanelModel.shared.selectedIndex = 0
        ClipService.shared.searchText = ""
        // Refresh from disk: history may have changed (CLI, other windows).
        ClipService.shared.reload()

        position(panel)
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Closes the panel and optionally hands focus back to the previous app.
    @discardableResult
    func hide(restoreFocus: Bool = true) -> NSRunningApplication? {
        panel?.orderOut(nil)
        let previous = previousApp
        previousApp = nil
        if restoreFocus {
            previous?.activate()
        }
        return previous
    }

    // MARK: - Setup

    private func ensurePanel() -> ClipPanel {
        if let panel { return panel }

        let panel = ClipPanel(contentRect: NSRect(x: 0, y: 0, width: 460, height: 560))
        panel.contentView = NSHostingView(rootView: PanelView())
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

    private func capturePreviousApp() {
        guard let front = NSWorkspace.shared.frontmostApplication,
              front.bundleIdentifier != Bundle.main.bundleIdentifier else { return }
        previousApp = front
    }

    // MARK: - Keyboard

    /// Returns `true` when the event was consumed by the panel.
    func handleKey(_ event: NSEvent) -> Bool {
        let items = PanelModel.shared.filtered(ClipService.shared.items)
        guard !items.isEmpty else {
            if event.keyCode == 53 { // Esc
                hide()
                return true
            }
            return false
        }

        PanelModel.shared.clamp(count: items.count)
        let index = PanelModel.shared.selectedIndex
        let command = event.modifierFlags.contains(.command)

        switch event.keyCode {
        case 126: // ↑
            PanelModel.shared.move(by: -1, count: items.count)
            return true
        case 125: // ↓
            PanelModel.shared.move(by: 1, count: items.count)
            return true
        case 36, 76: // Return / Enter
            guard items.indices.contains(index) else { return true }
            if command {
                PasteCoordinator.shared.copyOnly(items[index])
            } else {
                PasteCoordinator.shared.paste(items[index])
            }
            return true
        case 53: // Esc
            hide()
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