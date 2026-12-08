import XCTest
@testable import PortlaneCore

final class InterfaceIconMetricsTests: XCTestCase {
    func testBiometricDividerHasClearanceAndDoesNotReduceButton() {
        let text = VaultFieldAccessoryLayout.textFrame(width: 356, height: 34, textHeight: 20, hasBiometric: true)
        let button = VaultFieldAccessoryLayout.buttonFrame(width: 356, height: 34)
        let separator = VaultFieldAccessoryLayout.separatorFrame(width: 356, height: 34)
        XCTAssertEqual(separator, CGRect(x: 317, y: 6, width: 1, height: 22))
        XCTAssertEqual(button.size, CGSize(width: 30, height: 34))
        XCTAssertGreaterThan(separator.minX, text.maxX)
        XCTAssertGreaterThan(button.minX, separator.maxX)
        XCTAssertEqual(text.midY, button.midY)
        XCTAssertEqual(separator.midY, button.midY)
    }
    func testNoBiometricPreservesFullFieldWidth() {
        let rect = VaultFieldAccessoryLayout.textFrame(width: 356, height: 34, textHeight: 20, hasBiometric: false)
        XCTAssertEqual(rect, CGRect(x: 10, y: 7, width: 336, height: 20))
    }
}

extension InterfaceIconMetricsTests {
    private func points(_ glyph: InterfaceGlyph) -> [CGPoint] {
        glyph.commands.compactMap { command in
            switch command { case let .move(p), let .line(p): return p; default: return nil }
        }
    }
    func testDisclosurePathsHaveMatchingCenteredSourceBounds() {
        for glyph in InterfaceGlyph.allCases where glyph.isDisclosure {
            let p = points(glyph)
            let xs = p.map(\.x), ys = p.map(\.y)
            XCTAssertEqual(max(xs.max()! - xs.min()!, ys.max()! - ys.min()!), 12)
            XCTAssertEqual(xs.max()! + xs.min()!, 24)
            XCTAssertEqual(ys.max()! + ys.min()!, 24)
        }
    }
    func testDisclosureDirectionsAreRotationsNotRescalings() {
        let down = points(.chevronDown)
        XCTAssertEqual(points(.chevronUp), down.map { CGPoint(x: $0.x, y: 24 - $0.y) })
        XCTAssertEqual(points(.chevronRight), down.map { CGPoint(x: $0.y, y: $0.x) })
        XCTAssertEqual(points(.chevronLeft), down.map { CGPoint(x: 24 - $0.y, y: $0.x) })
    }
    func testDisclosureIsSmallerThanActionEnvelope() {
        for glyph in [InterfaceGlyph.chevronUp, .chevronDown, .chevronLeft, .chevronRight] {
            XCTAssertEqual(glyph.canvas, 12)
            XCTAssertEqual(glyph.stroke, 1.4)
            XCTAssertEqual(glyph.paintedSpan, 9)
            XCTAssertLessThan(glyph.canvas, InterfaceGlyph.actionCanvas)
        }
    }
}
