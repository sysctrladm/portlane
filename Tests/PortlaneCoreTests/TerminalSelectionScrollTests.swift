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
    func testDistanceUsesVerticalEdgeOnly() {
        XCTAssertEqual(TerminalSelectionScroll.distance(at: CGPoint(x: -100, y: 10), in: bounds), 10)
        XCTAssertEqual(TerminalSelectionScroll.distance(at: CGPoint(x: 500, y: 245), in: bounds), 25)
        XCTAssertEqual(TerminalSelectionScroll.distance(at: CGPoint(x: 500, y: 120), in: bounds), 0)
    }
    func testSpeedTargetsAndBounds() {
        for (distance, rate) in [(0.0, 20.0), (25, 40), (75, 80), (175, 160), (10000, 160), (-10, 20)] {
            XCTAssertEqual(TerminalSelectionScroll.linesPerSecond(distance: CGFloat(distance)), rate, accuracy: 0.0001)
        }
        XCTAssertEqual(TerminalSelectionScroll.linesPerSecond(distance: .infinity), 20)
        XCTAssertNil(TerminalSelectionScroll.direction(at: CGPoint(x: 0, y: CGFloat.nan), in: bounds, flipped: true))
    }
    func testNominalRatesInBothDirections() {
        for direction in [TerminalSelectionScroll.Direction.up, .down] {
            for (distance, rate) in [(0, 20), (25, 40), (75, 80), (175, 160)] {
                var pacer = TerminalSelectionScroll.Pacer()
                let steps = (0..<40).map { _ in pacer.lines(direction: direction, distance: CGFloat(distance)) }
                XCTAssertEqual(steps.reduce(0, +), rate)
                XCTAssertTrue(steps.allSatisfy { (0...4).contains($0) })
            }
        }
    }
    func testFractionalRateDoesNotLoseLines() {
        var pacer = TerminalSelectionScroll.Pacer()
        let total = (0..<400).reduce(0) { total, _ in
            total + pacer.lines(direction: .up, distance: 13)
        }
        XCTAssertLessThanOrEqual(abs(total - 304), 1)
    }
    func testReversalAndResetDiscardFractionalCredit() {
        var pacer = TerminalSelectionScroll.Pacer()
        XCTAssertEqual(pacer.lines(direction: .up, distance: 0), 0)
        XCTAssertEqual(pacer.lines(direction: .down, distance: 0), 0)
        XCTAssertEqual(pacer.lines(direction: .down, distance: 0), 1)
        XCTAssertEqual(pacer.lines(direction: .down, distance: 0), 0)
        pacer.reset()
        XCTAssertEqual(pacer.lines(direction: .down, distance: 0), 0)
        XCTAssertEqual(pacer.lines(direction: .down, distance: 0), 1)
    }
    func testSpeedAdjustsImmediatelyAndStaysBounded() {
        var pacer = TerminalSelectionScroll.Pacer()
        XCTAssertEqual(pacer.lines(direction: .up, distance: 0), 0)
        XCTAssertEqual(pacer.lines(direction: .up, distance: 100000), 4)
        XCTAssertEqual(pacer.lines(direction: .up, distance: 0), 1)
        XCTAssertEqual(pacer.lines(direction: .up, distance: 0), 0)
    }
}
