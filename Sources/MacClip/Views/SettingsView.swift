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
    @State private var cdhash = "-"
    @Bindable private var updates = UpdateChecker.shared
    @Bindable private var pet = PetController.shared
    @State private var isVisible = false

    var body: some View {
        Form {
            Section("记录") {
                Toggle("暂停记录剪贴板", isOn: $service.isPaused)
                    .help("临时停止记录新内容，已有历史不受影响")

                Stepper(value: $maxItems, in: 20...5000, step: 20) {
                    Text("最多保留 \(maxItems) 条")
                }

                Stepper(value: $maxAgeDays, in: 1...365, step: 1) {
                    Text("最长保留 \(maxAgeDays) 天")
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
                .onChange(of: hotkeyPreset) { _, _ in
                    NotificationCenter.default.post(name: Preferences.hotkeyDidChange, object: nil)
                }
            }

            Section("自动粘贴（辅助功能权限）") {
                permissionStatus

                if !coordinator.isAutoPasteAvailable {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("在「系统设置 → 隐私与安全性 → 辅助功能」里把 MacClip 的开关打开", systemImage: "1.circle")
                        Label("开关打开后本页会自动变为「已授权」，无需重启", systemImage: "2.circle")
                        Label("如果开关是开着的但仍无效，点下面的「重置并重新授权」", systemImage: "3.circle")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                HStack {
                    Button("打开辅助功能设置") {
                        AccessibilityGate.openSystemSettings()
                    }
                    Button("重置并重新授权") {
                        coordinator.resetAndRequestAccessibility()
                    }
                    .help("清除失效的旧授权记录，然后重新请求（重建 App 后常用）")
                    Button("重新检查") {
                        coordinator.refreshPermission()
                    }
                }

                Text("注意：这一项在「隐私与安全性 → 辅助功能」，不是「通用 → 登录项」。本版已改为证书签名，重新构建 App 后授权依然有效，无需再次打开开关。")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("外观") {
                Toggle("显示桌面小宠物", isOn: $pet.visibility)

                Picker("小宠物大小", selection: $pet.sizeSetting) {
                    ForEach(PetSize.allCases, id: \.self) { size in
                        Text(size.title).tag(size)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(!pet.isVisible)

                HStack {
                    Button("重置位置") { pet.resetPosition() }
                        .disabled(!pet.isVisible)
                    Button("预览气泡") { pet.announce(kind: .text, count: 1) }
                        .disabled(!pet.isVisible)
                    Spacer()
                }

                HStack {
                    Button("重置面板位置") {
                        PanelController.shared.resetPanelPosition()
                    }
                    Spacer()
                }

                Text("剪贴板面板可拖动顶部细条移动；默认屏幕居中，拖动后会记住位置。")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)

                Text("小宠物浮在窗口之上，可拖动；单击呼出面板，右键有菜单。")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)

                Toggle("在 Dock 中显示", isOn: Binding(
                    get: { Preferences.showDockIcon },
                    set: { newValue in
                        Preferences.showDockIcon = newValue
                        NotificationCenter.default.post(name: Preferences.dockIconDidChange, object: nil)
                    }
                ))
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
                    Button("仅清理非置顶", role: .destructive) {
                        ClipService.shared.clearAll(keepPinned: true)
                    }
                    Button("清理全部历史", role: .destructive) {
                        ClipService.shared.clearAll(keepPinned: false)
                    }
                }
                Text(ClipStore.defaultDirectory().path)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Section("更新") {
                HStack(alignment: .firstTextBaseline) {
                    Text("更新源")
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 12)
                    Text(Preferences.bakedUpdateFeedURL)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                        .help(Preferences.bakedUpdateFeedURL)
                }

                HStack {
                    Button("立即检查") {
                        Task { await updates.checkInteractively() }
                    }
                    if let update = updates.available {
                        Button("下载 \(update.version)") {
                            updates.openDownload()
                        }
                    }
                    Spacer()
                    Text("当前 v\(updates.currentVersion)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let checked = updates.lastChecked {
                    Text("上次检查：\(checked.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                Text("更新源已内置，无需配置。每 24 小时自动检查一次；有新版本时菜单栏会提示下载。")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("诊断") {
                LabeledContent("可执行文件") {
                    Text(Bundle.main.bundlePath)
                        .font(.caption2)
                        .textSelection(.enabled)
                }
                LabeledContent("签名哈希") {
                    Text(cdhash)
                        .font(.caption2.monospaced())
                        .textSelection(.enabled)
                }
                Text("授权是按这个哈希绑定的；哈希变了就要重新授权。")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            isVisible = true
            refreshLoginState()
            coordinator.refreshPermission()
        }
        .onDisappear { isVisible = false }
        .task {
            cdhash = AccessibilityGate.currentCDHash() ?? "-"
            // Live-detect the moment the user flips the switch in System Settings.
            while !Task.isCancelled {
                if isVisible { coordinator.refreshPermission() }
                try? await Task.sleep(for: .seconds(1.5))
            }
        }
    }

    @ViewBuilder
    private var permissionStatus: some View {
        HStack(spacing: 8) {
            Image(systemName: coordinator.isAutoPasteAvailable
                  ? "checkmark.seal.fill"
                  : "exclamationmark.triangle.fill")
                .foregroundStyle(coordinator.isAutoPasteAvailable ? Color.green : Color.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(coordinator.isAutoPasteAvailable ? "已授权：回车可直接粘贴到上一个应用" : "未授权：回车只会复制到剪贴板")
                    .font(.callout)
                if !coordinator.isAutoPasteAvailable {
                    Text("需要「辅助功能」权限才能模拟 ⌘V")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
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