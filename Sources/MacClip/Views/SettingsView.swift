import SwiftUI
import AppKit
import ServiceManagement
import ClipCore

struct SettingsView: View {
    @Bindable private var service = ClipService.shared
    @Bindable private var coordinator = PasteCoordinator.shared

    @AppStorage(Preferences.retentionItemsKey) private var maxItems = RetentionPolicy.default.maxItems
    @AppStorage(Preferences.retentionDaysKey) private var maxAgeDays = RetentionPolicy.default.maxAgeDays
    @AppStorage(Preferences.hotkeyPresetKey) private var hotkeyPreset = Preferences.defaultHotkey
    @State private var launchAtLogin = false
    @State private var launchAtLoginError: String?

    var body: some View {
        Form {
            Section("记录") {
                Toggle("暂停记录剪贴板", isOn: $service.isPaused)
                    .help("临时停止记录新内容，已有历史不受影响")

                HStack {
                    Text("最多保留")
                    Stepper(value: $maxItems, in: 20...5000, step: 20) {
                        Text("\(maxItems) 条")
                    }
                }

                HStack {
                    Text("最长保留")
                    Stepper(value: $maxAgeDays, in: 1...365, step: 1) {
                        Text("\(maxAgeDays) 天")
                    }
                }

                Text("置顶的记录不会被自动清理。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("快捷键") {
                Picker("呼出面板", selection: $hotkeyPreset) {
                    Text("⌥⌘V").tag("optionCommandV")
                    Text("⌃⌘V").tag("controlCommandV")
                    Text("⇧⌘V").tag("commandShiftV")
                }
                .pickerStyle(.segmented)
            }

            Section("粘贴") {
                HStack(spacing: 8) {
                    Image(systemName: coordinator.isAutoPasteAvailable
                          ? "checkmark.shield.fill"
                          : "exclamationmark.shield.fill")
                        .foregroundStyle(coordinator.isAutoPasteAvailable ? .green : .orange)
                    Text(coordinator.isAutoPasteAvailable
                         ? "已获得辅助功能权限，回车可直接粘贴"
                         : "未获得辅助功能权限，回车仅复制到剪贴板")
                        .font(.callout)
                }
                HStack {
                    Button("打开系统设置授权") {
                        coordinator.requestAccessibility()
                    }
                    Button("重新检查") {
                        coordinator.refreshPermission()
                    }
                }
            }

            Section("启动") {
                Toggle("开机时自动启动", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        updateLoginItem(newValue)
                    }
                if let launchAtLoginError {
                    Text(launchAtLoginError)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Section("数据") {
                HStack {
                    Button("打开数据目录") {
                        NSWorkspace.shared.open(ClipStore.defaultDirectory())
                    }
                    Button("清理全部历史", role: .destructive) {
                        ClipService.shared.clearAll(keepPinned: false)
                    }
                    Button("仅清理非置顶", role: .destructive) {
                        ClipService.shared.clearAll(keepPinned: true)
                    }
                }
                Text(ClipStore.defaultDirectory().path)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 560)
        .onAppear {
            refreshLoginState()
            coordinator.refreshPermission()
        }
    }

    private func updateLoginItem(_ enabled: Bool) {
        launchAtLoginError = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            launchAtLoginError = "设置失败：\(error.localizedDescription)"
            refreshLoginState()
        }
    }

    private func refreshLoginState() {
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}