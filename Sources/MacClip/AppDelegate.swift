import AppKit
import ClipCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let hotkey = HotkeyManager()
    /// The app that was frontmost before we launched; used by the --paste-first hook.
    private var launchFrontmostApp: NSRunningApplication?

    func applicationWillFinishLaunching(_ notification: Notification) {
        launchFrontmostApp = NSWorkspace.shared.frontmostApplication
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        applyActivationPolicy()
        NotificationCenter.default.addObserver(
            forName: Preferences.dockIconDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyActivationPolicy() }
        }

        installMainMenu()

        ClipService.shared.start()
        PasteCoordinator.shared.refreshPermission()
        PetController.shared.start()

        // First launch after install (or after a rebuild invalidated the grant):
        // ask once so the user is not left wondering why auto-paste is off.
        if !AccessibilityGate.isTrusted,
           !UserDefaults.standard.bool(forKey: "didRequestAccessibility") {
            UserDefaults.standard.set(true, forKey: "didRequestAccessibility")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                PasteCoordinator.shared.requestAccessibility()
            }
        }

        hotkey.onPress = {
            PanelController.shared.toggle()
        }
        registerHotkey()

        NotificationCenter.default.addObserver(
            forName: Preferences.hotkeyDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.registerHotkey()
        }

        let arguments = CommandLine.arguments

        if arguments.contains("--check-update") {
            Task {
                await UpdateChecker.shared.check(auto: false)
                let checker = UpdateChecker.shared
                print("current=\(checker.currentVersion)")
                print("available=\(checker.available?.version ?? "-")")
                print("url=\(checker.available?.url ?? "-")")
                print("error=\(checker.lastError ?? "-")")
                exit(0)
            }
            return
        }

        if arguments.contains("--ax-prompt") {
            NSLog("MacClip: reset=%@", String(describing: AccessibilityGate.resetApproval()))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                AccessibilityGate.requestPrompt()
                AccessibilityGate.openSystemSettings()
                for delay in [1.0, 2.5, 4.0] {
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                        NSLog("MacClip: t+%.1f trusted=%@", delay, String(describing: AccessibilityGate.isTrusted))
                        if delay == 4.0 { exit(0) }
                    }
                }
            }
            return
        }

        // Writes the app's own trust state to a file. Must be launched via
        // LaunchServices ("open -a … --args"), otherwise macOS attributes the
        // process to the terminal and the answer is meaningless.
        if let flagIndex = arguments.firstIndex(of: "--ax-report"), arguments.count > flagIndex + 1 {
            let path = arguments[flagIndex + 1]
            let report = "trusted=\(AccessibilityGate.isTrusted)\n"
                + "cdhash=\(AccessibilityGate.currentCDHash() ?? "-")\n"
                + "path=\(Bundle.main.bundlePath)\n"
            try? report.write(toFile: path, atomically: true, encoding: .utf8)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { exit(0) }
            return
        }

        if arguments.contains("--ax-status") {
            print("bundleId=\(Bundle.main.bundleIdentifier ?? "-")")
            print("bundlePath=\(Bundle.main.bundlePath)")
            print("trusted=\(AccessibilityGate.isTrusted)")
            print("cdhash=\(AccessibilityGate.currentCDHash() ?? "-")")
            exit(0)
        }

        if let flagIndex = arguments.firstIndex(of: "--snapshot-pet") {
            let path = arguments[flagIndex + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { exit(0) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                SnapshotWriter.writePet(to: path) { exit(0) }
            }
            return
        }

        if let flagIndex = arguments.firstIndex(of: "--snapshot-settings") {
            let path = arguments[flagIndex + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { exit(0) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                SnapshotWriter.writeSettings(to: path) { exit(0) }
            }
            return
        }

        if let flagIndex = arguments.firstIndex(of: "--snapshot-onboarding") {
            let path = arguments[flagIndex + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { exit(0) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                SnapshotWriter.writeOnboarding(to: path) { exit(0) }
            }
            return
        }

        // Renders the panel to a PNG for visual verification (`--snapshot <path>`).
        if let flagIndex = arguments.firstIndex(of: "--snapshot"), arguments.count > flagIndex + 1 {
            let path = arguments[flagIndex + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { exit(0) } // safety net
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                SnapshotWriter.writePanel(to: path) { exit(0) }
            }
            return
        }

        if arguments.contains("--open-settings") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                SettingsWindowController.shared.show()
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { exit(0) }
            }
            return
        }

        // First launch: explain the hotkey and the Accessibility requirement.
        if !Preferences.didCompleteOnboarding {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                OnboardingWindowController.shared.show()
            }
        }

        // Silent daily check when a feed URL is configured.
        Task { await UpdateChecker.shared.check(auto: true) }

        if arguments.contains("--demo-panel") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                PanelController.shared.show()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    let panel = PanelController.shared.panel
                    NSLog("MacClip: appActive=%@ keyWindow=%@",
                          String(describing: NSApp.isActive),
                          String(describing: panel?.isKeyWindow ?? false))
                }
            }
        }

        // Exercises the real paste path headlessly (`--paste-first`).
        if arguments.contains("--paste-first") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                if let item = ClipService.shared.items.first {
                    if let target = self.launchFrontmostApp,
                       target.bundleIdentifier != Bundle.main.bundleIdentifier {
                        PanelController.shared.setPreviousApp(target)
                    }
                    PasteCoordinator.shared.paste(item)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { exit(0) }
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Clicking the Dock icon with no visible window should bring up the panel.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            MainActor.assumeIsolated { PanelController.shared.show() }
        }
        return true
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        let actions = ContextActions.shared

        let panel = NSMenuItem(title: "打开剪贴板面板", action: #selector(ContextActions.openPanel), keyEquivalent: "")
        panel.target = actions
        menu.addItem(panel)

        menu.addItem(.separator())

        let petTitle = PetController.shared.isVisible ? "隐藏小宠物" : "显示小宠物"
        let pet = NSMenuItem(title: petTitle, action: #selector(ContextActions.togglePet), keyEquivalent: "")
        pet.target = actions
        menu.addItem(pet)

        let pauseTitle = ClipService.shared.isPaused ? "恢复记录" : "暂停记录"
        let pause = NSMenuItem(title: pauseTitle, action: #selector(ContextActions.togglePause), keyEquivalent: "")
        pause.target = actions
        menu.addItem(pause)

        menu.addItem(.separator())

        let settings = NSMenuItem(title: "设置…", action: #selector(ContextActions.openSettings), keyEquivalent: "")
        settings.target = actions
        menu.addItem(settings)

        let quit = NSMenuItem(title: "退出 MacClip", action: #selector(ContextActions.quit), keyEquivalent: "")
        quit.target = actions
        menu.addItem(quit)

        return menu
    }

    private func applyActivationPolicy() {
        NSApp.setActivationPolicy(Preferences.showDockIcon ? .regular : .accessory)
    }

    private func registerHotkey() {
        let preset = HotkeyManager.Preset(rawValue: Preferences.hotkeyPreset) ?? .optionCommandV
        if !hotkey.register(preset: preset) {
            NSLog("MacClip: hotkey registration failed for %@", preset.rawValue)
        }
    }

    // MARK: - Main menu

    /// Without a main menu the app has no menu-bar commands at all while one of
    /// its windows is active — and, more importantly, text fields lose ⌘C/⌘V/⌘A
    /// because those come from an Edit menu.
    private func installMainMenu() {
        let mainMenu = NSMenu()

        // App menu
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(
            withTitle: "关于 MacClip",
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: ""
        )
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "欢迎向导…", action: #selector(showOnboarding), keyEquivalent: "")
        appMenu.addItem(withTitle: "设置…", action: #selector(showSettings), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: "退出 MacClip",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        appItem.submenu = appMenu

        // Edit menu: drives the panel search field and the settings fields.
        let editItem = NSMenuItem()
        mainMenu.addItem(editItem)
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu

        NSApp.mainMenu = mainMenu
    }

    @objc private func showOnboarding() {
        // Menu actions always arrive on the main thread.
        MainActor.assumeIsolated {
            NSApp.activate(ignoringOtherApps: true)
            OnboardingWindowController.shared.show()
        }
    }

    @objc private func showSettings() {
        MainActor.assumeIsolated {
            SettingsWindowController.shared.show()
        }
    }
}
