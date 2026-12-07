import Foundation

/// Id-based list selection.
///
/// The panel's list changes while it is open (new captures arrive, filters
/// change). Storing an **index** would silently point at a different row after
/// such a change — the cause of two rows appearing selected and Enter pasting
/// the wrong entry. Everything here is expressed in item ids instead.
public struct SelectionState: Equatable, Sendable {
    public private(set) var selectedID: Int64?

    public init(selectedID: Int64? = nil) {
        self.selectedID = selectedID
    }

    public mutating func clear() {
        selectedID = nil
    }

    /// Keeps the selection if it is still present, otherwise falls back to the
    /// first id (nil when the list is empty).
    public mutating func sync(with ids: [Int64]) {
        if let selectedID, ids.contains(selectedID) { return }
        selectedID = ids.first
    }

    public mutating func select(_ id: Int64) {
        selectedID = id
    }

    public func index(in ids: [Int64]) -> Int? {
        guard let selectedID else { return nil }
        return ids.firstIndex(of: selectedID)
    }

    /// Moves by `delta`, clamped to the list bounds.
    public mutating func move(by delta: Int, in ids: [Int64]) {
        guard !ids.isEmpty else {
            selectedID = nil
            return
        }
        let current = index(in: ids) ?? 0
        let target = min(max(0, current + delta), ids.count - 1)
        selectedID = ids[target]
    }
}
