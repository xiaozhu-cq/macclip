import Foundation
import Observation
import ClipCore

/// Selection state for the panel list. Kept separate from `ClipService` so the
/// panel can be re-shown without losing where the user was.
@MainActor
@Observable
final class PanelModel {
    static let shared = PanelModel()

    var selectedIndex: Int = 0
    var kindFilter: ClipKind?

    func reset() {
        selectedIndex = 0
        kindFilter = nil
    }

    func clamp(count: Int) {
        guard count > 0 else {
            selectedIndex = 0
            return
        }
        selectedIndex = min(max(0, selectedIndex), count - 1)
    }

    func move(by delta: Int, count: Int) {
        guard count > 0 else { return }
        selectedIndex = min(max(0, selectedIndex + delta), count - 1)
    }

    /// Items visible with the current kind filter applied.
    func filtered(_ items: [ClipItem]) -> [ClipItem] {
        guard let kindFilter else { return items }
        return items.filter { $0.kind == kindFilter }
    }

    func select(_ index: Int, count: Int) {
        guard count > 0 else { return }
        selectedIndex = min(max(0, index), count - 1)
    }
}