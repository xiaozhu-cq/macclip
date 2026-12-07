import AppKit
import Carbon.HIToolbox

/// Global hotkey via the Carbon hotkey API: unlike `NSEvent` global monitors it
/// works without the Accessibility permission, which matters because the paste
/// step needs that permission but the hotkey must never depend on it.
final class HotkeyManager {
    enum Preset: String, CaseIterable, Identifiable {
        case optionCommandV
        case controlCommandV
        case commandShiftV

        var id: String { rawValue }

        var title: String {
            switch self {
            case .optionCommandV: return "⌥⌘V"
            case .controlCommandV: return "⌃⌘V"
            case .commandShiftV: return "⇧⌘V"
            }
        }

        var keyCode: UInt32 { UInt32(kVK_ANSI_V) }

        var modifiers: UInt32 {
            switch self {
            case .optionCommandV: return UInt32(optionKey | cmdKey)
            case .controlCommandV: return UInt32(controlKey | cmdKey)
            case .commandShiftV: return UInt32(cmdKey | shiftKey)
            }
        }
    }

    private static let signature: OSType = 0x4D_43_4C_50 // 'MCLP'

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private(set) var isRegistered = false
    var onPress: (() -> Void)?

    deinit {
        unregister()
    }

    @discardableResult
    func register(preset: Preset = .optionCommandV) -> Bool {
        unregister()

        if handlerRef == nil {
            var eventType = EventTypeSpec(
                eventClass: OSType(kEventClassKeyboard),
                eventKind: UInt32(kEventHotKeyPressed)
            )
            let status = InstallEventHandler(
                GetApplicationEventTarget(),
                { _, _, userData -> OSStatus in
                    guard let userData else { return OSStatus(eventNotHandledErr) }
                    let manager = Unmanaged<HotkeyManager>
                        .fromOpaque(userData)
                        .takeUnretainedValue()
                    DispatchQueue.main.async { manager.onPress?() }
                    return noErr
                },
                1,
                &eventType,
                Unmanaged.passUnretained(self).toOpaque(),
                &handlerRef
            )
            guard status == noErr else { return false }
        }

        let hotKeyID = EventHotKeyID(signature: Self.signature, id: 1)
        let status = RegisterEventHotKey(
            preset.keyCode,
            preset.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
        isRegistered = status == noErr
        return isRegistered
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        isRegistered = false
    }
}