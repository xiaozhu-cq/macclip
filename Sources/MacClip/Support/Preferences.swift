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
}