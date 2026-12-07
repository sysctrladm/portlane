import Foundation
import XCTest
@testable import PortlaneCore

final class TerminalViewportTests: XCTestCase {
    func testDefaultPadding() {
        XCTAssertEqual(TerminalViewport.content(in: CGRect(x: 0, y: 0, width: 800, height: 500)), CGRect(x: 12, y: 10, width: 776, height: 480))
    }
    func testCustomPaddingAndOrigin() {
        XCTAssertEqual(TerminalViewport.content(in: CGRect(x: 8, y: 9, width: 200, height: 100), horizontal: 16, vertical: 0), CGRect(x: 24, y: 9, width: 168, height: 100))
    }
    func testNarrowSplitPreservesContent() {
        XCTAssertEqual(TerminalViewport.content(in: CGRect(x: 0, y: 0, width: 48, height: 42), horizontal: 24, vertical: 24), CGRect(x: 4, y: 1, width: 40, height: 40))
    }
    func testCorruptedPreferenceIsClamped() {
        let bounds = CGRect(x: 0, y: 0, width: 200, height: 100)
        XCTAssertEqual(TerminalViewport.content(in: bounds, horizontal: -15, vertical: 100), CGRect(x: 0, y: 24, width: 200, height: 52))
        XCTAssertEqual(TerminalViewport.content(in: bounds, horizontal: .nan, vertical: .infinity), CGRect(x: 12, y: 10, width: 176, height: 80))
    }
}
