import AppKit
import ApplicationServices
import Security

/// Wraps the Accessibility (TCC) checks needed to synthesise ⌘V in another app.
/// The rest of the app degrades gracefully when this is not granted.
enum AccessibilityGate {
    static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// Shows the system prompt that adds the app to the Accessibility list.
    @discardableResult
    static func requestPrompt() -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    static func openSystemSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        if let url { NSWorkspace.shared.open(url) }
    }

    /// Clears the TCC record for this bundle id.
    ///
    /// Needed because ad-hoc signing ties the grant to the binary's cdhash: every
    /// rebuild produces a new cdhash, macOS then treats the app as a different
    /// program and the entry keeps showing as enabled while doing nothing.
    @discardableResult
    static func resetApproval() -> Bool {
        guard let bundleID = Bundle.main.bundleIdentifier else { return false }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        process.arguments = ["reset", "Accessibility", bundleID]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    /// cdhash of the running bundle, for diagnostics: this is the value macOS
    /// pins an ad-hoc signed grant to.
    static func currentCDHash() -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        process.arguments = ["-dv", "--verbose=4", Bundle.main.bundlePath]
        let pipe = Pipe()
        process.standardError = pipe
        process.standardOutput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let output = String(decoding: data, as: UTF8.self)
        for line in output.split(separator: "\n") where line.hasPrefix("CandidateCDHash sha256=") {
            return String(line.dropFirst("CandidateCDHash sha256=".count))
        }
        for line in output.split(separator: "\n") where line.hasPrefix("CDHash=") {
            return String(line.dropFirst("CDHash=".count))
        }
        return nil
    }
}

/// Posts a synthetic ⌘V into the frontmost application.
enum PasteKeySender {
    static func sendCommandV() {
        guard let source = CGEventSource(stateID: .combinedSessionState) else { return }
        let keyCode: CGKeyCode = 0x09 // kVK_ANSI_V

        let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true)
        down?.flags = .maskCommand
        let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        up?.flags = .maskCommand

        down?.post(tap: .cgAnnotatedSessionEventTap)
        up?.post(tap: .cgAnnotatedSessionEventTap)
    }
}