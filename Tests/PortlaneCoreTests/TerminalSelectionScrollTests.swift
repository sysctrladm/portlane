import XCTest
@testable import PortlaneCore

final class TerminalSelectionScrollTests: XCTestCase {
    let bounds = CGRect(x: 10, y: 20, width: 100, height: 200)
    func testBothDirectionsInFlippedAndUnflippedViews() {
        let low = CGPoint(x: 50, y: 19), high = CGPoint(x: 50, y: 220)
        XCTAssertEqual(TerminalSelectionScroll.direction(at: low, in: bounds, flipped: false), .down)
        XCTAssertEqual(TerminalSelectionScroll.direction(at: high, in: bounds, flipped: false), .up)
        XCTAssertEqual(TerminalSelectionScroll.direction(at: low, in: bounds, flipped: true), .up)
        XCTAssertEqual(TerminalSelectionScroll.direction(at: high, in: bounds, flipped: true), .down)
    }
    func testNoScrollInsideOrAtHorizontalEdges() {
        for point in [CGPoint(x: 0, y: 20), CGPoint(x: 111, y: 219), CGPoint(x: 50, y: 120)] {
            XCTAssertNil(TerminalSelectionScroll.direction(at: point, in: bounds, flipped: false))
        }
        XCTAssertNil(TerminalSelectionScroll.direction(at: .zero, in: .zero, flipped: false))
    }
    func testClampsInsideGrid() {
        XCTAssertEqual(TerminalSelectionScroll.clamped(CGPoint(x: -100, y: -100), in: bounds), CGPoint(x: 10, y: 20))
        XCTAssertEqual(TerminalSelectionScroll.clamped(CGPoint(x: 200, y: 400), in: bounds), CGPoint(x: 109, y: 219))
    }
}
