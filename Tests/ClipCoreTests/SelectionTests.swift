import Testing
@testable import ClipCore

@Suite("Selection state")
struct SelectionTests {
    private func ids(_ values: Int64...) -> [Int64] { values }

    @Test("sync selects the first row when nothing is selected")
    func syncInitial() {
        var state = SelectionState()
        state.sync(with: ids(7, 8, 9))
        #expect(state.selectedID == 7)
        #expect(state.index(in: ids(7, 8, 9)) == 0)
    }

    @Test("sync keeps the selection while the item still exists")
    func syncKeeps() {
        var state = SelectionState(selectedID: 8)
        state.sync(with: ids(9, 8, 7, 6)) // new captures pushed rows down
        #expect(state.selectedID == 8)
        #expect(state.index(in: ids(9, 8, 7, 6)) == 1)
    }

    @Test("sync falls back to the first row when the selected item disappears")
    func syncFallsBack() {
        var state = SelectionState(selectedID: 42)
        state.sync(with: ids(3, 4))
        #expect(state.selectedID == 3)
    }

    @Test("empty list clears the selection")
    func emptyList() {
        var state = SelectionState(selectedID: 1)
        state.sync(with: ids())
        #expect(state.selectedID == nil)
    }

    @Test("move clamps at both ends")
    func moveClamps() {
        var state = SelectionState(selectedID: 10)
        let list = ids(10, 11, 12)
        state.move(by: -1, in: list)
        #expect(state.selectedID == 10)
        state.move(by: 1, in: list)
        state.move(by: 1, in: list)
        #expect(state.selectedID == 12)
        state.move(by: 5, in: list)
        #expect(state.selectedID == 12)
    }

    @Test("move on an empty list clears the selection")
    func moveEmpty() {
        var state = SelectionState(selectedID: 1)
        state.move(by: 1, in: ids())
        #expect(state.selectedID == nil)
    }

    @Test("selection survives content changes instead of jumping rows")
    func survivesReorder() {
        var state = SelectionState()
        state.sync(with: ids(1, 2, 3))
        state.move(by: 2, in: ids(1, 2, 3)) // row 3, id 3
        #expect(state.selectedID == 3)

        // A new capture arrives at the top: id 3 is now at index 3, and it must
        // still be the selected row (previously the index 2 pointed at id 2).
        let afterCapture = ids(4, 1, 2, 3)
        state.sync(with: afterCapture)
        #expect(state.selectedID == 3)
        #expect(state.index(in: afterCapture) == 3)
    }
}
