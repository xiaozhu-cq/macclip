import Foundation

/// Window-drag math.
///
/// The important bit: a drag must be computed from **absolute pointer
/// coordinates captured once at drag start**, never from a translation value
/// measured in the window's own coordinate space. The latter makes the window
/// chase its own movement and produces visible jitter.
public enum DragGeometry {
    public static func movedOrigin(
        startOrigin: CGPoint,
        startMouse: CGPoint,
        currentMouse: CGPoint
    ) -> CGPoint {
        CGPoint(
            x: startOrigin.x + (currentMouse.x - startMouse.x),
            y: startOrigin.y + (currentMouse.y - startMouse.y)
        )
    }
}
