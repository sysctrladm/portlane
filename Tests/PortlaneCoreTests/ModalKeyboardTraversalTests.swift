import XCTest
@testable import PortlaneCore

final class ModalKeyboardTraversalTests: XCTestCase {
    func testNeutralSurfaceStartsAtCancelOrLastAction() {
        XCTAssertEqual(ModalKeyboardTraversal.candidates(current: nil, eligible: [true, true], backwards: false), [0, 1])
        XCTAssertEqual(ModalKeyboardTraversal.candidates(current: nil, eligible: [true, true], backwards: true), [1, 0])
    }
    func testCancelToConfirmAndBackInTwoActionDialog() {
        XCTAssertEqual(ModalKeyboardTraversal.candidates(current: 0, eligible: [true, true], backwards: false).first, 1)
        XCTAssertEqual(ModalKeyboardTraversal.candidates(current: 1, eligible: [true, true], backwards: true).first, 0)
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

final class ModalReturnActivationTests: XCTestCase {
    func testFocusedConfirmationConfirmsOnceOnReleaseForBothReturnKeys() {
        for key: UInt16 in [36, 76] {
            var activation = ModalReturnActivation()
            activation.press(key: key, repeated: false, confirmationFocused: true)
            activation.press(key: key, repeated: true, confirmationFocused: true)
            XCTAssertEqual(activation.release(key: key, eligible: true, confirmationFocused: true), .confirm)
            XCTAssertNil(activation.release(key: key, eligible: true, confirmationFocused: true))
        }
    }
    func testNeutralOrCancelFocusRemainsSafe() {
        var activation = ModalReturnActivation()
        activation.press(key: 36, repeated: false, confirmationFocused: false)
        XCTAssertEqual(activation.release(key: 36, eligible: true, confirmationFocused: false), .cancel)
    }
    func testFocusChangeCannotConfirmOrCancel() {
        for focused in [false, true] {
            var activation = ModalReturnActivation()
            activation.press(key: 36, repeated: false, confirmationFocused: focused)
            XCTAssertNil(activation.release(key: 36, eligible: true, confirmationFocused: !focused))
        }
    }
    func testCancelledOrIneligiblePressCannotConfirm() {
        var activation = ModalReturnActivation()
        activation.press(key: 36, repeated: false, confirmationFocused: true)
        activation.cancel()
        XCTAssertNil(activation.release(key: 36, eligible: true, confirmationFocused: true))
        activation.press(key: 36, repeated: false, confirmationFocused: true)
        XCTAssertNil(activation.release(key: 36, eligible: false, confirmationFocused: true))
    }
    func testRepeatWithoutInitialPressAndMismatchedReleaseAreIgnored() {
        var activation = ModalReturnActivation()
        activation.press(key: 36, repeated: true, confirmationFocused: true)
        XCTAssertNil(activation.release(key: 36, eligible: true, confirmationFocused: true))
        activation.press(key: 36, repeated: false, confirmationFocused: true)
        XCTAssertNil(activation.release(key: 76, eligible: true, confirmationFocused: true))
        XCTAssertNil(activation.release(key: 36, eligible: true, confirmationFocused: true))
    }
}
