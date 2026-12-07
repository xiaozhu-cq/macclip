import Foundation
import Observation
import ClipCore

/// Selection state for the panel list.
///
/// Selection is stored by **item id**, never by row index: the list changes
/// underneath the panel (new captures arrive, search filters), and an index
/// would then point at a different row — which used to leave two rows looking
/// selected and made Enter paste the wrong entry.
@MainActor
@Observable
final class PanelModel {
    static let shared = PanelModel()

    private var state = SelectionState()
    var kindFilter: ClipKind?

    var selectedID: Int64? { state.selectedID }

    func reset() {
        state.clear()
        kindFilter = nil
    }

    /// Keeps the current selection if it still exists, otherwise selects the
    /// first visible row.
    func sync(with items: [ClipItem]) {
        state.sync(with: items.map(\.id))
    }

    func select(_ item: ClipItem) {
        state.select(item.id)
    }

    func index(in items: [ClipItem]) -> Int? {
        state.index(in: items.map(\.id))
    }

    func move(by delta: Int, in items: [ClipItem]) {
        state.move(by: delta, in: items.map(\.id))
    }

    /// Items visible with the current kind filter applied.
    func filtered(_ items: [ClipItem]) -> [ClipItem] {
        guard let kindFilter else { return items }
        return items.filter { $0.kind == kindFilter }
    }
}