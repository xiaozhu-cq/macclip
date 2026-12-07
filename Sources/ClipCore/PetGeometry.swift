import Foundation

/// Size presets for the desktop pet.
public enum PetSize: String, CaseIterable, Sendable {
    case small
    case medium
    case large

    public var title: String {
        switch self {
        case .small: return "小"
        case .medium: return "中"
        case .large: return "大"
        }
    }

    /// Body width in points. The body is slightly taller than wide (see PetView).
    public var bodyWidth: CGFloat {
        switch self {
        case .small: return 76
        case .medium: return 96
        case .large: return 124
        }
    }

    public var bodyHeight: CGFloat { bodyWidth * 1.1 }

    /// Window frame must be larger than the body: the soft halo bleeds outward
    /// and the bubble needs room above, otherwise the blur is clipped into a
    /// hard rectangle by the window bounds.
    public var windowSize: CGSize {
        let padding = bodyWidth * 0.42
        let bubble = bodyWidth * 0.5
        return CGSize(width: bodyWidth + padding * 2, height: bodyHeight + padding * 2 + bubble)
    }

    public static var stored: PetSize {
        PetSize(rawValue: UserDefaults.standard.string(forKey: PreferencesKey.petSize) ?? "") ?? .medium
    }

    public func persist() {
        UserDefaults.standard.set(rawValue, forKey: PreferencesKey.petSize)
    }
}

public enum PreferencesKey {
    public static let petSize = "petSize"
    public static let petVisible = "petVisible"
    public static let petOriginX = "petOriginX"
    public static let petOriginY = "petOriginY"
    public static let showDockIcon = "showDockIcon"
}

/// Pure geometry helpers for placing the pet window.
///
/// Everything here is a function of plain values so it can be unit tested
/// without AppKit windows attached.
public enum PetGeometry {
    /// Keeps the window fully inside `frame`. If the window is bigger than the
    /// frame it is pinned to the frame's top-left.
    public static func clamp(origin: CGPoint, size: CGSize, into frame: CGRect) -> CGPoint {
        let maxX = frame.maxX - size.width
        let maxY = frame.maxY - size.height

        guard maxX >= frame.minX, maxY >= frame.minY else {
            return CGPoint(x: frame.minX, y: frame.minY)
        }
        return CGPoint(
            x: min(max(origin.x, frame.minX), maxX),
            y: min(max(origin.y, frame.minY), maxY)
        )
    }

    /// Bottom-right resting spot, used on first launch and when a saved position
    /// no longer lands on any attached display.
    public static func defaultOrigin(size: CGSize, in frame: CGRect, margin: CGFloat = 24) -> CGPoint {
        let x = frame.maxX - size.width - margin
        let y = frame.minY + margin
        return clamp(origin: CGPoint(x: x, y: y), size: size, into: frame)
    }

    /// Restores a saved origin, clamping it into whichever screen still makes
    /// sense; falls back to `fallbackFrame` when the point is off every display.
    public static func restoredOrigin(
        saved: CGPoint?,
        size: CGSize,
        screenFrames: [CGRect],
        fallbackFrame: CGRect
    ) -> CGPoint {
        restore(
            saved: saved,
            size: size,
            screenFrames: screenFrames,
            fallbackFrame: fallbackFrame,
            whenMissing: defaultOrigin(size: size, in: fallbackFrame)
        )
    }

    /// Restores a saved origin, or uses `whenMissing` (clamped) when there is no
    /// usable saved position. Used by the clip panel, which defaults to center.
    public static func restore(
        saved: CGPoint?,
        size: CGSize,
        screenFrames: [CGRect],
        fallbackFrame: CGRect,
        whenMissing: CGPoint
    ) -> CGPoint {
        guard let saved else {
            return clamp(origin: whenMissing, size: size, into: fallbackFrame)
        }

        // Prefer the screen whose visible frame contains the saved point.
        if let host = screenFrames.first(where: { $0.insetBy(dx: -4, dy: -4).contains(saved) }) {
            return clamp(origin: saved, size: size, into: host)
        }
        // Otherwise the window may still be partially reachable on some screen.
        if let host = screenFrames.first(where: { $0.intersects(CGRect(origin: saved, size: size)) }) {
            return clamp(origin: saved, size: size, into: host)
        }
        return clamp(origin: whenMissing, size: size, into: fallbackFrame)
    }

    /// Centred in `frame` — the clip panel's default resting place.
    public static func centeredOrigin(size: CGSize, in frame: CGRect) -> CGPoint {
        CGPoint(
            x: frame.midX - size.width / 2,
            y: frame.midY - size.height / 2
        )
    }
}