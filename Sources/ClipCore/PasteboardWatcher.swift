import AppKit

/// Polls the pasteboard `changeCount`. AppKit offers no change notification, so a
/// short timer is the standard approach; 0.3s keeps CPU effectively free while
/// still feeling instant.
public final class PasteboardWatcher {
    public typealias CaptureHandler = (ClipPayload, String?) -> Void

    private let pasteboard: NSPasteboard
    private var timer: Timer?
    private var lastChangeCount: Int

    /// Set while the app itself writes to the pasteboard, to avoid re-capturing
    /// the content it just restored.
    public var isPaused = false
    public var onCapture: CaptureHandler?
    public var onSkipped: ((PasteboardClassifier.Rejection) -> Void)?

    public init(pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
        self.lastChangeCount = pasteboard.changeCount
    }

    deinit {
        timer?.invalidate()
    }

    public func start(interval: TimeInterval = 0.3) {
        guard timer == nil else { return }
        lastChangeCount = pasteboard.changeCount
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            self?.poll()
        }
        timer.tolerance = interval * 0.25
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Tells the watcher that the given change count came from our own write.
    public func suppress(changeCount: Int) {
        lastChangeCount = changeCount
    }

    /// Re-syncs with the current pasteboard without emitting a capture.
    public func markCurrent() {
        lastChangeCount = pasteboard.changeCount
    }

    /// Forces an immediate poll (used after pause/resume).
    public func poll() {
        let current = pasteboard.changeCount
        guard current != lastChangeCount else { return }
        lastChangeCount = current
        guard !isPaused else { return }

        let result = PasteboardClassifier.evaluate(pasteboard)
        if let payload = result.payload {
            let source = NSWorkspace.shared.frontmostApplication?.localizedName
            onCapture?(payload, source)
        } else if let rejection = result.rejection, rejection != .unsupported {
            onSkipped?(rejection)
        }
    }
}