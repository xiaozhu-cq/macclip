import SwiftUI
import AppKit
import ClipCore

@main
struct MacClipApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Bindable private var service = ClipService.shared
    @Bindable private var updates = UpdateChecker.shared
    @Bindable private var pet = PetController.shared

    var body: some Scene {
        MenuBarExtra("MacClip", systemImage: service.isPaused ? "pause.circle" : "list.clipboard") {
            Button("打开面板") {
                PanelController.shared.show()
            }
            .keyboardShortcut("v", modifiers: [.option])

            Divider()

            Toggle("暂停记录", isOn: $service.isPaused)

            Button("清空历史（保留置顶）") {
                service.clearAll(keepPinned: true)
            }

            Divider()

            Toggle("显示小宠物", isOn: $pet.visibility)

            Toggle("在 Dock 中显示", isOn: Binding(
                get: { Preferences.showDockIcon },
                set: { newValue in
                    Preferences.showDockIcon = newValue
                    NotificationCenter.default.post(name: Preferences.dockIconDidChange, object: nil)
                }
            ))

            Divider()

            Button("欢迎向导…") {
                OnboardingWindowController.shared.show()
            }

            if let update = updates.available {
                Button("发现新版本 \(update.version) — 点击下载") {
                    updates.openDownload()
                }
            } else {
                Button("检查更新…") {
                    Task { await updates.checkInteractively() }
                }
            }

            Divider()

            Button("打开数据目录") {
                NSWorkspace.shared.open(ClipStore.defaultDirectory())
            }

            Button("设置…") {
                SettingsWindowController.shared.show()
            }
            .keyboardShortcut(",", modifiers: .command)

            Divider()

            Button("退出 MacClip") {
                NSApplication.shared.terminate(nil)
            }
        }
        .menuBarExtraStyle(.menu)
    }
}