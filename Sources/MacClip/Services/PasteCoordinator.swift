import AppKit
import SwiftUI
import ClipCore

/// Restores a history row into the pasteboard and, when allowed, pastes it into
/// the app the user was in before opening the panel.
@MainActor
@Observable
final class PasteCoordinator {
    static let shared = PasteCoordinator()

    /// Last user-visible outcome, surfaced by the panel footer.
    private(set) var notice: String?
    private(set) var isAutoPasteAvailable = false

    private init() {}

    func refreshPermission() {
        isAutoPasteAvailable = AccessibilityGate.isTrusted
    }

    /// Enter / click on a row.
    func paste(_ item: ClipItem) {
        guard performCopy(item) else { return }

        if AccessibilityGate.isTrusted {
            let previous = PanelController.shared.hide(restoreFocus: false)
            previous?.activate()
            // Give the other app a beat to become frontmost before posting ⌘V.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                PasteKeySender.sendCommandV()
            }
        } else {
            _ = PanelController.shared.hide(restoreFocus: true)
            NoticeHUD.shared.show("已复制 · 按 ⌘V 粘贴")
        }
    }

    /// ⌘↵: put it on the pasteboard but never synthesise keystrokes.
    func copyOnly(_ item: ClipItem) {
        guard performCopy(item) else { return }
        _ = PanelController.shared.hide(restoreFocus: true)
        NoticeHUD.shared.show("已复制")
    }

    func requestAccessibility() {
        AccessibilityGate.requestPrompt()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            AccessibilityGate.openSystemSettings()
        }
    }

    /// Clears a stale TCC record (typical after a rebuild) and asks again.
    func resetAndRequestAccessibility() {
        AccessibilityGate.resetApproval()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            AccessibilityGate.requestPrompt()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                AccessibilityGate.openSystemSettings()
            }
        }
    }

    // MARK: - Internals

    private func performCopy(_ item: ClipItem) -> Bool {
        let imageData = ClipService.shared.imageData(for: item)
        let result = ClipboardWriter.write(item, imageData: imageData)

        if !result.ok {
            notice = result.message
            return false
        }
        notice = result.message

        // Never re-capture what we just restored.
        ClipService.shared.suppressPasteboard()
        ClipService.shared.markUsed(item)
        return true
    }
}