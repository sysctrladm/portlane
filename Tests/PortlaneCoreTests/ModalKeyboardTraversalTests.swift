import XCTest
@testable import PortlaneCore

final class ModalKeyboardTraversalTests: XCTestCase {
    func testNeutralSurfaceStartsAtCancelOrLastAction() {
        XCTAssertEqual(ModalKeyboardTraversal.candidates(current: nil, eligible: [true, true], backwards: false), [0, 1])
        XCTAssertEqual(ModalKeyboardTraversal.candidates(current: nil, eligible: [true, true], backwards: true), [1, 0])
    }
    func testBothDirectionsWrap() {
        XCTAssertEqual(ModalKeyboardTraversal.candidates(current: 0, eligible: [true, true, true], backwards: false), [1, 2, 0])
        XCTAssertEqual(ModalKeyboardTraversal.candidates(current: 0, eligible: [true, true, true], backwards: true), [2, 1, 0])
        XCTAssertEqual(ModalKeyboardTraversal.candidates(current: 2, eligible: [true, true, true], backwards: false), [0, 1, 2])
    }
    func testDisabledAndHiddenControlsSkipped() {
        XCTAssertEqual(ModalKeyboardTraversal.candidates(current: 0, eligible: [true, false, true, false], backwards: false), [2, 0])
        XCTAssertEqual(ModalKeyboardTraversal.candidates(current: 2, eligible: [true, false, true, false], backwards: true), [0, 2])
    }
    func testBusyAndEmptyDialogsHaveNoCandidate() {
        XCTAssertEqual(ModalKeyboardTraversal.candidates(current: nil, eligible: [], backwards: false), [])
        XCTAssertEqual(ModalKeyboardTraversal.candidates(current: 0, eligible: [false, false], backwards: true), [])
    }
    func testSingleEnabledControlRemainsFocused() {
        XCTAssertEqual(ModalKeyboardTraversal.candidates(current: 1, eligible: [false, true, false], backwards: false), [1])
    }
    func testInvalidCurrentIndexUsesNeutralOrder() {
        XCTAssertEqual(ModalKeyboardTraversal.candidates(current: 99, eligible: [false, true, true], backwards: true), [2, 1])
    }
}
