import AppKit
import SwiftUI
import ClipCore

/// Renders the panel into a PNG without needing Screen Recording permission.
/// Used for visual verification during development (`--snapshot <path>`).
///
/// A hosting view outside a window has no backing store, so the panel is shown in
/// a short-lived borderless window and captured with `cacheDisplay`.
@MainActor
enum SnapshotWriter {
    private static var window: NSWindow?

    static func writePanel(to path: String, completion: @escaping () -> Void) {
        write(rootView: AnyView(debugStack()), size: NSSize(width: DesignTokens.panelWidth, height: DesignTokens.panelHeight), to: path, completion: completion)
    }

    static func writeOnboarding(to path: String, completion: @escaping () -> Void) {
        write(rootView: AnyView(onboardingStack()), size: NSSize(width: 520, height: 540), to: path, completion: completion)
    }

    private static func debugStack() -> some View {
        // Force a light appearance on a white backdrop: the real panel sits on
        // vibrancy, which cannot be captured offscreen, so this keeps text legible.
        ZStack {
            LinearGradient(colors: [Color(red: 0.36, green: 0.30, blue: 0.78),
                                    Color(red: 0.16, green: 0.52, blue: 0.80),
                                    Color(red: 0.16, green: 0.70, blue: 0.66)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            PanelView()
        }
        .frame(width: DesignTokens.panelWidth, height: DesignTokens.panelHeight)
        .environment(\.colorScheme, .dark)
    }

    static func writeSettings(to path: String, completion: @escaping () -> Void) {
        write(rootView: AnyView(SettingsView().environment(\.colorScheme, .dark)),
              size: NSSize(width: 460, height: 1010),
              to: path,
              completion: completion)
    }

    /// Renders the pet in idle / blink / bubble states for visual review.
    static func writePet(to path: String, completion: @escaping () -> Void) {
        let view = ZStack {
            LinearGradient(colors: [Color(white: 0.97), Color(white: 0.85)],
                           startPoint: .top, endPoint: .bottom)

            HStack(alignment: .bottom, spacing: 26) {
                petCell(title: "静息", bubble: nil, blink: false)
                petCell(title: "眨眼", bubble: nil, blink: true)
                petCell(title: "复制提示", bubble: "已复制文本", blink: false)
            }
            .padding(22)
        }
        .frame(width: 520, height: 300)
        .environment(\.colorScheme, .dark)

        write(rootView: AnyView(view), size: NSSize(width: 520, height: 300), to: path, completion: completion)
    }

    private static func petCell(title: String, bubble: String?, blink: Bool) -> some View {
        VStack(spacing: 4) {
            if let bubble {
                PetBubble(text: bubble, width: PetSize.medium.bodyWidth)
            }
            PetCharacter(bodyWidth: PetSize.medium.bodyWidth, blink: blink)
            Text(title)
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
        }
    }

    private static func onboardingStack() -> some View {
        OnboardingView(onFinish: {})
            .environment(\.colorScheme, .dark)
    }

    static func write(rootView: AnyView, size: NSSize, to path: String, completion: @escaping () -> Void) {
        let hosting = NSHostingView(rootView: rootView)
        // Mirror the panel's real layer clipping so the snapshot shows the
        // same rounded shape users see.
        hosting.wantsLayer = true
        hosting.layer?.cornerRadius = DesignTokens.panelCorner
        hosting.layer?.cornerCurve = .continuous
        hosting.layer?.masksToBounds = true
        hosting.frame = NSRect(origin: .zero, size: size)

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .floating
        window.contentView = hosting
        window.setFrameOrigin(NSPoint(x: 60, y: 60))
        window.orderFront(nil)
        Self.window = window

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            hosting.layoutSubtreeIfNeeded()
            if let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) {
                hosting.cacheDisplay(in: hosting.bounds, to: rep)
                if let data = rep.representation(using: .png, properties: [:]) {
                    try? data.write(to: URL(fileURLWithPath: path))
                }
            }
            window.orderOut(nil)
            Self.window = nil
            completion()
        }
    }
}
