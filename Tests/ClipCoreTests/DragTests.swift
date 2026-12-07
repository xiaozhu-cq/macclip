import Testing
import Foundation
@testable import ClipCore

@Suite("Window drag math")
struct DragTests {
    @Test("no movement keeps the origin")
    func stationary() {
        let origin = DragGeometry.movedOrigin(
            startOrigin: CGPoint(x: 100, y: 200),
            startMouse: CGPoint(x: 500, y: 500),
            currentMouse: CGPoint(x: 500, y: 500)
        )
        #expect(origin == CGPoint(x: 100, y: 200))
    }

    @Test("pointer delta applies directly to the window origin")
    func moves() {
        let origin = DragGeometry.movedOrigin(
            startOrigin: CGPoint(x: 100, y: 200),
            startMouse: CGPoint(x: 500, y: 500),
            currentMouse: CGPoint(x: 560, y: 440)
        )
        #expect(origin == CGPoint(x: 160, y: 140))
    }

    @Test("the result depends only on absolute deltas, not on repeated application")
    func noFeedbackLoop() {
        let start = CGPoint(x: 0, y: 0)
        let mouseStart = CGPoint(x: 300, y: 300)

        // Simulate the pointer moving 40pt to the right in one step.
        let first = DragGeometry.movedOrigin(startOrigin: start, startMouse: mouseStart,
                                             currentMouse: CGPoint(x: 340, y: 300))
        // Asking again with the same pointer position must return the same origin,
        // otherwise the window would creep on every frame.
        let second = DragGeometry.movedOrigin(startOrigin: start, startMouse: mouseStart,
                                              currentMouse: CGPoint(x: 340, y: 300))
        #expect(first == second)
        #expect(first == CGPoint(x: 40, y: 0))
    }
}
