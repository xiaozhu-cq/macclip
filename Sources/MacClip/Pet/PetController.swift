import AppKit
import Observation
import SwiftUI
import ClipCore

/// Owns the desktop pet: window lifetime, position persistence, idle animation
/// timing and the bubble that reacts to clipboard captures.
@MainActor
@Observable
final class PetController {
    static let shared = PetController()

    private(set) var size: PetSize = .medium
    private(set) var isVisible = false
    private(set) var bubbleText: String?
    private(set) var isBlinking = false
    private(set) var tilt: Double = 0
    private(set) var hop: CGFloat = 0
    var isHovering = false

    private var window: PetWindow?
    private var blinkTimer: Timer?
    private var tiltTimer: Timer?
    private var bubbleTask: Task<Void, Never>?
    private var captureObserver: NSObjectProtocol?

    private init() {}

    // MARK: - Lifecycle

    func start() {
        size = PetSize.stored

        if UserDefaults.standard.object(forKey: PreferencesKey.petVisible) == nil {
            UserDefaults.standard.set(true, forKey: PreferencesKey.petVisible)
        }

        observeCaptures()
        scheduleBlink()
        scheduleTilt()

        if UserDefaults.standard.bool(forKey: PreferencesKey.petVisible) {
            show()
        }
    }

    func show() {
        UserDefaults.standard.set(true, forKey: PreferencesKey.petVisible)
        let window = ensureWindow()
        window.orderFrontRegardless()
        isVisible = true
    }

    func hide() {
        UserDefaults.standard.set(false, forKey: PreferencesKey.petVisible)
        window?.orderOut(nil)
        isVisible = false
        bubbleText = nil
    }

    func toggle() {
        isVisible ? hide() : show()
    }

    // MARK: - Size & position

    func setSize(_ newSize: PetSize) {
        size = newSize
        newSize.persist()

        guard let window else { return }
        let origin = PetGeometry.clamp(
            origin: window.frame.origin,
            size: newSize.windowSize,
            into: currentScreenFrame(for: window.frame.origin) ?? fallbackScreenFrame
        )
        window.setFrame(NSRect(origin: origin, size: newSize.windowSize), display: true)
        persistPosition()
        window.contentView = makeHostingView()
    }

    /// Bindable mirrors of the pet state, so SwiftUI toggles can use `$pet.…`
    /// (Observation tracks property reads made while evaluating `body`; reads
    /// inside a `Binding.get` closure are not tracked reliably).
    var visibility: Bool {
        get { isVisible }
        set { newValue ? show() : hide() }
    }

    var sizeSetting: PetSize {
        get { size }
        set { setSize(newValue) }
    }

    /// Current window origin (used by the drag gesture's start point).
    var windowOrigin: CGPoint {
        window?.frame.origin ?? .zero
    }

    func moveWindow(to origin: CGPoint, clampedInto clampFrame: CGRect? = nil) {
        guard let window else { return }
        let screen = clampFrame
            ?? currentScreenFrame(for: NSEvent.mouseLocation)
            ?? fallbackScreenFrame
        let clamped = PetGeometry.clamp(origin: origin, size: window.frame.size, into: screen)
        window.setFrameOrigin(clamped)
    }

    /// Visible frame of the screen the pet currently sits on.
    func currentClampFrame() -> CGRect {
        let anchor = window?.frame.origin ?? NSEvent.mouseLocation
        return currentScreenFrame(for: anchor) ?? fallbackScreenFrame
    }

    func persistPosition() {
        guard let window else { return }
        UserDefaults.standard.set(Double(window.frame.origin.x), forKey: PreferencesKey.petOriginX)
        UserDefaults.standard.set(Double(window.frame.origin.y), forKey: PreferencesKey.petOriginY)
    }

    func resetPosition() {
        guard let window else { return }
        let origin = PetGeometry.defaultOrigin(size: window.frame.size, in: fallbackScreenFrame)
        window.setFrameOrigin(origin)
        persistPosition()
    }

    // MARK: - Interaction

    func openPanel() {
        PanelController.shared.show()
    }

    // MARK: - Bubble

    func announce(kind: ClipKind, count: Int) {
        bubbleTask?.cancel()
        withAnimation(.easeOut(duration: 0.18)) {
            bubbleText = CaptureAnnouncement.text(kind: kind, count: count)
        }
        hopOnce()

        bubbleTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(.easeIn(duration: 0.25)) { self?.bubbleText = nil }
            }
        }
    }

    // MARK: - Internals

    private func ensureWindow() -> PetWindow {
        if let window { return window }

        let frame = NSRect(
            origin: restoredOrigin(for: size.windowSize),
            size: size.windowSize
        )
        let window = PetWindow(frame: frame)
        window.contentView = makeHostingView()
        self.window = window
        return window
    }

    private func makeHostingView() -> NSView {
        let hosting = NSHostingView(rootView: PetView(controller: self))
        hosting.frame = NSRect(origin: .zero, size: size.windowSize)
        return hosting
    }

    private func restoredOrigin(for windowSize: CGSize) -> CGPoint {
        let defaults = UserDefaults.standard
        var saved: CGPoint?
        if defaults.object(forKey: PreferencesKey.petOriginX) != nil {
            saved = CGPoint(
                x: defaults.double(forKey: PreferencesKey.petOriginX),
                y: defaults.double(forKey: PreferencesKey.petOriginY)
            )
        }

        let screens = NSScreen.screens.map(\.visibleFrame)
        return PetGeometry.restoredOrigin(
            saved: saved,
            size: windowSize,
            screenFrames: screens,
            fallbackFrame: fallbackScreenFrame
        )
    }

    private var fallbackScreenFrame: CGRect {
        (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
            ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
    }

    private func currentScreenFrame(for point: CGPoint) -> CGRect? {
        NSScreen.screens.first { $0.visibleFrame.contains(point) }?.visibleFrame
    }

    private func observeCaptures() {
        guard captureObserver == nil else { return }
        captureObserver = NotificationCenter.default.addObserver(
            forName: .macClipDidCapture,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self else { return }
            let kind = note.userInfo?[CaptureNotificationKey.kind] as? ClipKind ?? .text
            let count = note.userInfo?[CaptureNotificationKey.count] as? Int ?? 1
            MainActor.assumeIsolated {
                guard self.isVisible else { return }
                self.announce(kind: kind, count: count)
            }
        }
    }

    // MARK: - Idle animation

    private func scheduleBlink() {
        blinkTimer?.invalidate()
        let delay = Double.random(in: 3.5...6.5)
        blinkTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.isBlinking = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    self.isBlinking = false
                    self.scheduleBlink()
                }
            }
        }
    }

    private func scheduleTilt() {
        tiltTimer?.invalidate()
        let delay = Double.random(in: 8...14)
        tiltTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                withAnimation(.spring(response: 0.5, dampingFraction: 0.5)) {
                    self.tilt = self.tilt == 0 ? Double.random(in: -2.5...2.5) : 0
                }
                self.scheduleTilt()
            }
        }
    }

    private func hopOnce() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) {
            hop = 8
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) {
                self.hop = 0
            }
        }
    }
}

/// Menu item targets (NSMenuItem needs an @objc object).
@MainActor
final class ContextActions: NSObject {
    static let shared = ContextActions()

    @objc func openPanel() { PanelController.shared.show() }

    @objc func togglePause() {
        ClipService.shared.isPaused.toggle()
    }

    @objc func openSettings() {
        SettingsWindowController.shared.show()
    }

    @objc func hidePet() {
        PetController.shared.hide()
    }

    @objc func togglePet() {
        PetController.shared.toggle()
    }

    @objc func quit() {
        NSApplication.shared.terminate(nil)
    }
}