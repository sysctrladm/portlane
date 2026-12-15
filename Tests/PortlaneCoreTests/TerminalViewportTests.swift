import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import XCTest
@testable import PortlaneCore

final class TerminalViewportTests: XCTestCase {
    func testDefaultPadding() {
        XCTAssertEqual(TerminalViewport.content(in: CGRect(x: 0, y: 0, width: 800, height: 500)), CGRect(x: 10, y: 10, width: 780, height: 480))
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
        XCTAssertEqual(TerminalViewport.content(in: bounds, horizontal: .nan, vertical: .infinity), CGRect(x: 10, y: 10, width: 180, height: 80))
    }
    func testFullHeightEdgeScrollbar() {
        let bounds = CGRect(x: 0, y: 0, width: 800, height: 500)
        let text = TerminalViewport.content(in: bounds)
        let scrollbar = TerminalViewport.scrollbar(in: bounds, width: 15)
        XCTAssertEqual(scrollbar, CGRect(x: 785, y: 0, width: 15, height: 500))
        XCTAssertEqual(text, CGRect(x: 10, y: 10, width: 780, height: 480))
    }
    func testScrollbarHandlesNonzeroOriginAndNarrowBounds() {
        XCTAssertEqual(TerminalViewport.scrollbar(in: CGRect(x: 8, y: 9, width: 200, height: 100), width: 15), CGRect(x: 193, y: 9, width: 15, height: 100))
        XCTAssertEqual(TerminalViewport.scrollbar(in: CGRect(x: 0, y: 0, width: 8, height: 42), width: 15), CGRect(x: 0, y: 0, width: 8, height: 42))
    }
    func testCenteringDistributesUnusedHeight() {
        let bounds = CGRect(x: 0, y: 0, width: 800, height: 500)
        let padded = TerminalViewport.content(in: bounds)
        let grid = TerminalViewport.centeredRows(in: padded, rowHeight: 17)
        XCTAssertEqual(grid, CGRect(x: 10, y: 12, width: 780, height: 476))
        XCTAssertEqual(grid.minY - bounds.minY, bounds.maxY - grid.maxY)
        XCTAssertEqual(TerminalViewport.scrollbar(in: bounds, width: 15).height, 500)
    }
    func testExactRowsKeepOriginalFrame() {
        let viewport = CGRect(x: 10, y: 10, width: 200, height: 480)
        XCTAssertEqual(TerminalViewport.centeredRows(in: viewport, rowHeight: 16), viewport)
    }
    func testCustomPaddingAndFractionalMetrics() {
        let bounds = CGRect(x: 8, y: 9, width: 200, height: 100)
        let padded = TerminalViewport.content(in: bounds, horizontal: 16, vertical: 4)
        let grid = TerminalViewport.centeredRows(in: padded, rowHeight: 13.5)
        XCTAssertEqual(grid, CGRect(x: 24, y: 18.5, width: 168, height: 81))
        XCTAssertEqual(grid.minY - bounds.minY, bounds.maxY - grid.maxY)
    }
    func testInvalidAndTooSmallMetricsPreserveViewport() {
        let viewport = CGRect(x: 5, y: 3, width: 40, height: 40)
        for height in [CGFloat(0), -1, .nan, .infinity, 0.5, 41] {
            XCTAssertEqual(TerminalViewport.centeredRows(in: viewport, rowHeight: height), viewport)
        }
    }
    func testResizingRetainsWholeRowCapacityAndSymmetry() {
        for rowHeight in [CGFloat(10), 13.3, 16, 17.5, 19.2, 28, 33.125] {
            for height in stride(from: 40.0, through: 1000, by: 0.5) {
                let bounds = CGRect(x: 4, y: 9, width: 215, height: height)
                let padded = TerminalViewport.content(in: bounds)
                let grid = TerminalViewport.centeredRows(in: padded, rowHeight: rowHeight)
                XCTAssertEqual((grid.height / rowHeight).rounded(.down), (padded.height / rowHeight).rounded(.down))
                XCTAssertEqual(grid.minY - bounds.minY, bounds.maxY - grid.maxY, accuracy: 0.000001)
                XCTAssertLessThanOrEqual(grid.height, padded.height)
                XCTAssertEqual(grid.width, padded.width)
                XCTAssertEqual(grid.minX, padded.minX)
            }
        }
    }
}
