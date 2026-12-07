import SwiftUI
import AppKit

/// First-run tour. Explains the two things that actually confuse new users:
/// how the panel is summoned, and why auto-paste needs Accessibility.
struct OnboardingView: View {
    let onFinish: () -> Void
    @Bindable private var coordinator = PasteCoordinator.shared

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    var body: some View {
        ZStack {
            Backdrop()
            GlassSurface(corner: 22) {
                VStack(spacing: 0) {
                    header
                    steps
                    permissionCard
                    Spacer(minLength: 0)
                    footer
                }
                .padding(.horizontal, 26)
                .padding(.top, 26)
                .padding(.bottom, 20)
            }
            .padding(18)
        }
        .frame(width: 520, height: 540)
        .task {
            // Keep the permission row live while the tour is open.
            while !Task.isCancelled {
                coordinator.refreshPermission()
                try? await Task.sleep(for: .seconds(1.2))
            }
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            Group {
                if let icon = NSApp.applicationIconImage {
                    Image(nsImage: icon).resizable()
                } else {
                    Image(systemName: "list.clipboard").resizable().padding(8)
                }
            }
            .frame(width: 56, height: 56)

            Text("MacClip 已就绪")
                .font(.system(size: 20, weight: .semibold))

            Text("菜单栏剪贴板历史 · 数据只存本机")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .padding(.bottom, 20)
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 14) {
            stepRow(icon: "doc.on.doc", title: "复制任意内容",
                    detail: "文本、图片、文件都会被自动记录")
            stepRow(icon: "command", title: "按 ⌥⌘V 呼出面板",
                    detail: "面板出现在鼠标旁，支持搜索与筛选")
            stepRow(icon: "arrow.turn.down.left", title: "回车直接粘贴",
                    detail: "内容会粘到刚才那个应用的光标处")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
        )
    }

    private func stepRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 22, height: 22)
                .background(Color.accentColor.opacity(0.15), in: RoundedRectangle(cornerRadius: 6, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 12.5, weight: .medium))
                Text(detail).font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
    }

    private var permissionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: coordinator.isAutoPasteAvailable
                      ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(coordinator.isAutoPasteAvailable ? Color.green : Color.orange)
                Text(coordinator.isAutoPasteAvailable
                     ? "自动粘贴已就绪"
                     : "还差一步：授权「辅助功能」")
                    .font(.system(size: 12.5, weight: .medium))
            }

            if !coordinator.isAutoPasteAvailable {
                Text("没有这项权限时，回车只会把内容复制到剪贴板，需要你自己按 ⌘V 粘贴。授权后即可一键粘贴。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                if coordinator.isAutoPasteAvailable {
                    Text("已授权，无需操作")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                } else {
                    Button("去授权") {
                        coordinator.requestAccessibility()
                    }
                    .controlSize(.small)
                    Button("重新检查") {
                        coordinator.refreshPermission()
                    }
                    .controlSize(.small)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
        )
        .padding(.top, 14)
    }

    private var footer: some View {
        HStack {
            Text("v\(version)")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
            Spacer()
            Button("稍后再说") {
                onFinish()
            }
            .controlSize(.large)
            Button("开始使用") {
                onFinish()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
        }
        .padding(.top, 16)
    }
}

/// Soft gradient so the glass card has something to refract.
private struct Backdrop: View {
    var body: some View {
        LinearGradient(
            colors: [
                Color(red: 0.30, green: 0.26, blue: 0.68),
                Color(red: 0.14, green: 0.44, blue: 0.72),
                Color(red: 0.12, green: 0.60, blue: 0.58),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

@MainActor
final class OnboardingWindowController: NSObject, NSWindowDelegate {
    static let shared = OnboardingWindowController()

    private var window: NSWindow?

    private override init() {
        super.init()
    }

    func show() {
        if let window {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }

        let view = OnboardingView { [weak self] in
            Preferences.didCompleteOnboarding = true
            self?.close()
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 540),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "欢迎使用 MacClip"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.contentView = NSHostingView(rootView: view)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        self.window = window

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func close() {
        Preferences.didCompleteOnboarding = true
        window?.orderOut(nil)
        window?.close()
        window = nil
    }
}
