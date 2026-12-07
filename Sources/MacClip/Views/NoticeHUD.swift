import AppKit
import SwiftUI

/// Small non-activating capsule that confirms what happened when the panel has
/// already closed (typically the "copied, press ⌘V" fallback).
@MainActor
final class NoticeHUD {
    static let shared = NoticeHUD()

    private var panel: NSPanel?
    private var hideWorkItem: DispatchWorkItem?

    func show(_ text: String, duration: TimeInterval = 1.6) {
        hideWorkItem?.cancel()

        let panel = ensurePanel()
        panel.contentView = NSHostingView(rootView: HUDContent(text: text))

        let size = NSSize(width: 260, height: 52)
        let pointer = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(pointer) } ?? NSScreen.main
        var origin = CGPoint(x: pointer.x - size.width / 2, y: pointer.y - size.height - 18)
        if let visible = screen?.visibleFrame {
            origin.x = min(max(visible.minX + 8, origin.x), visible.maxX - size.width - 8)
            origin.y = max(origin.y, visible.minY + 8)
        }
        panel.setFrame(NSRect(origin: origin, size: size), display: false)
        panel.orderFrontRegardless()

        let workItem = DispatchWorkItem { [weak panel] in
            panel?.orderOut(nil)
        }
        hideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: workItem)
    }

    private func ensurePanel() -> NSPanel {
        if let panel { return panel }
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 260, height: 52),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        self.panel = panel
        return panel
    }
}

private struct HUDContent: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.green)
            Text(text)
                .font(.system(size: 12, weight: .medium))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .glassPill()
        .background(
            Capsule().fill(Color.black.opacity(0.28))
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}