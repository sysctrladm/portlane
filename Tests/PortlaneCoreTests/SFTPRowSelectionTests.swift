import XCTest
@testable import PortlaneCore

final class SFTPRowSelectionTests: XCTestCase {
    private let rows = ["a", "b", "c", "d", "e"]

    func testPrimarySelectionReplacesPreviousSelection() {
        var state = SFTPRowSelection()
        XCTAssertEqual(state.select("c", visibleIDs: rows, current: ["a", "b"], click: .primary), ["c"])
        XCTAssertEqual(state.anchor, "c")
    }
    func testContextualClickSelectsNewRowAndPreservesSelectedGroup() {
        var state = SFTPRowSelection()
        XCTAssertEqual(state.select("b", visibleIDs: rows, current: ["a", "b"], click: .contextual), ["a", "b"])
        XCTAssertEqual(state.select("c", visibleIDs: rows, current: ["a", "b"], click: .contextual, command: true), ["c"])
        XCTAssertEqual(state.anchor, "c")
    }
    func testCommandToggleAndRepeatedClick() {
        var state = SFTPRowSelection()
        let both = state.select("b", visibleIDs: rows, current: ["a"], click: .primary, command: true)
        XCTAssertEqual(both, ["a", "b"])
        XCTAssertEqual(state.select("b", visibleIDs: rows, current: both, click: .primary, command: true, repeated: true), both)
        XCTAssertEqual(state.select("b", visibleIDs: rows, current: both, click: .primary, command: true), ["a"])
        XCTAssertEqual(state.select("c", visibleIDs: rows, current: ["a"], click: .primary, repeated: true), ["c"])
    }
    func testShiftRangeUsesVisibleOrderAndRetainsAnchor() {
        var state = SFTPRowSelection()
        let start = state.select("c", visibleIDs: rows, current: [], click: .primary)
        let expanded = state.select("e", visibleIDs: rows, current: start, click: .primary, shift: true)
        XCTAssertEqual(expanded, ["c", "d", "e"])
        XCTAssertEqual(state.select("b", visibleIDs: rows, current: expanded, click: .primary, shift: true), ["b", "c"])
        XCTAssertEqual(state.anchor, "c")
        XCTAssertEqual(state.select("e", visibleIDs: ["a", "b", "c", "e"], current: ["a", "c"], click: .primary, command: true, shift: true), ["a", "c", "e"])
    }
    func testInvalidOrClearedAnchorAndIndependentPanes() {
        var local = SFTPRowSelection(), remote = SFTPRowSelection()
        _ = local.select("a", visibleIDs: rows, current: [], click: .primary)
        _ = remote.select("d", visibleIDs: rows, current: [], click: .primary)
        XCTAssertEqual(local.select("c", visibleIDs: rows, current: ["a"], click: .primary, shift: true), ["a", "b", "c"])
        XCTAssertEqual(remote.select("e", visibleIDs: rows, current: ["d"], click: .primary, shift: true), ["d", "e"])
        XCTAssertEqual(local.select("e", visibleIDs: rows, current: [], click: .primary, shift: true), ["e"])
        XCTAssertEqual(local.select("missing", visibleIDs: rows, current: ["e"], click: .contextual), ["e"])
    }
}
