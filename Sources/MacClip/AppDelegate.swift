import AppKit
import ClipCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let hotkey = HotkeyManager()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Menu-bar-only app: no Dock icon, no main window at launch.
        NSApp.setActivationPolicy(.accessory)

        ClipService.shared.start()
        PasteCoordinator.shared.refreshPermission()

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

        if arguments.contains("--ax-status") {
            print("bundleId=\(Bundle.main.bundleIdentifier ?? "-")")
            print("bundlePath=\(Bundle.main.bundlePath)")
            print("trusted=\(AccessibilityGate.isTrusted)")
            print("cdhash=\(AccessibilityGate.currentCDHash() ?? "-")")
            exit(0)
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
                    PasteCoordinator.shared.paste(item)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { exit(0) }
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private func registerHotkey() {
        let preset = HotkeyManager.Preset(rawValue: Preferences.hotkeyPreset) ?? .optionCommandV
        if !hotkey.register(preset: preset) {
            NSLog("MacClip: hotkey registration failed for %@", preset.rawValue)
        }
    }
}