import Foundation
import ClipCore

/// UserDefaults-backed preferences shared by the menu bar, settings window and
/// the capture pipeline.
enum Preferences {
    static let hotkeyPresetKey = "hotkeyPreset"
    static let retentionItemsKey = "retentionMaxItems"
    static let retentionDaysKey = "retentionMaxAgeDays"

    static let defaultHotkey = "optionCommandV"

    static var hotkeyPreset: String {
        get { UserDefaults.standard.string(forKey: hotkeyPresetKey) ?? defaultHotkey }
        set { UserDefaults.standard.set(newValue, forKey: hotkeyPresetKey) }
    }

    static var maxItems: Int {
        get {
            let value = UserDefaults.standard.integer(forKey: retentionItemsKey)
            return value > 0 ? value : RetentionPolicy.default.maxItems
        }
        set { UserDefaults.standard.set(newValue, forKey: retentionItemsKey) }
    }

    static var maxAgeDays: Int {
        get {
            let value = UserDefaults.standard.integer(forKey: retentionDaysKey)
            return value > 0 ? value : RetentionPolicy.default.maxAgeDays
        }
        set { UserDefaults.standard.set(newValue, forKey: retentionDaysKey) }
    }

    static var retention: RetentionPolicy {
        RetentionPolicy(maxItems: maxItems, maxAgeDays: maxAgeDays)
    }

    static let hotkeyDidChange = Notification.Name("MacClipHotkeyDidChange")

    // MARK: - Clip panel position

    static let panelOriginXKey = "panelOriginX"
    static let panelOriginYKey = "panelOriginY"

    /// Saved panel origin; `nil` means "never dragged" → open centred.
    static var panelOrigin: CGPoint? {
        get {
            guard UserDefaults.standard.object(forKey: panelOriginXKey) != nil else { return nil }
            return CGPoint(
                x: UserDefaults.standard.double(forKey: panelOriginXKey),
                y: UserDefaults.standard.double(forKey: panelOriginYKey)
            )
        }
        set {
            guard let newValue else {
                UserDefaults.standard.removeObject(forKey: panelOriginXKey)
                UserDefaults.standard.removeObject(forKey: panelOriginYKey)
                return
            }
            UserDefaults.standard.set(Double(newValue.x), forKey: panelOriginXKey)
            UserDefaults.standard.set(Double(newValue.y), forKey: panelOriginYKey)
        }
    }
    static let dockIconDidChange = Notification.Name("MacClipDockIconDidChange")

    // MARK: - Dock icon & pet

    /// Dock icon is on by default; keeping it configurable lets people go back to
    /// a menu-bar-only setup.
    static var showDockIcon: Bool {
        get {
            guard UserDefaults.standard.object(forKey: PreferencesKey.showDockIcon) != nil else { return true }
            return UserDefaults.standard.bool(forKey: PreferencesKey.showDockIcon)
        }
        set { UserDefaults.standard.set(newValue, forKey: PreferencesKey.showDockIcon) }
    }

    static var petVisible: Bool {
        get {
            guard UserDefaults.standard.object(forKey: PreferencesKey.petVisible) != nil else { return true }
            return UserDefaults.standard.bool(forKey: PreferencesKey.petVisible)
        }
        set { UserDefaults.standard.set(newValue, forKey: PreferencesKey.petVisible) }
    }

    // MARK: - Updates & onboarding

    static let lastUpdateCheckKey = "lastUpdateCheck"
    static let didCompleteOnboardingKey = "didCompleteOnboarding"

    /// Baked-in update feed. Recipients must not have to configure anything, so
    /// this is a constant rather than a user-editable field.
    ///
    /// 自己 fork 后要改成自己的仓库地址，改这一行即可。
    static let bakedUpdateFeedURL =
        "https://raw.githubusercontent.com/xiaozhu-cq/macclip/main/releases/manifest.json"

    /// Read-only accessor used by the checker. `MACCLIP_UPDATE_FEED` exists only
    /// so tests can point at a local manifest without rebuilding.
    static var updateFeedURL: String {
        if let override = ProcessInfo.processInfo.environment["MACCLIP_UPDATE_FEED"],
           !override.isEmpty {
            return override
        }
        return bakedUpdateFeedURL
    }

    static var lastUpdateCheck: Date? {
        get { UserDefaults.standard.object(forKey: lastUpdateCheckKey) as? Date }
        set { UserDefaults.standard.set(newValue, forKey: lastUpdateCheckKey) }
    }

    static var didCompleteOnboarding: Bool {
        get { UserDefaults.standard.bool(forKey: didCompleteOnboardingKey) }
        set { UserDefaults.standard.set(newValue, forKey: didCompleteOnboardingKey) }
    }
}