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
    func testLucideOriginalSourceGridAndStroke() {
        XCTAssertEqual(InterfaceGlyph.sourceCanvas, 24)
        XCTAssertEqual(InterfaceGlyph.sourceStrokeWidth, 2)
        XCTAssertEqual(InterfaceGlyph.actionCanvas / InterfaceGlyph.sourceCanvas, 2.0 / 3.0, accuracy: 0.00001)
    }
    func testDisclosureArtworkUsesDedicatedOriginalGlyphs() {
        let glyphs = InterfaceGlyph.allCases.filter(\.isDisclosure)
        XCTAssertEqual(Set(glyphs.map(\.lucideName)), Set(["chevron-up", "chevron-down", "chevron-left", "chevron-right"]))
        XCTAssertTrue(glyphs.allSatisfy { $0.canvas == InterfaceGlyph.actionCanvas })
    }
    func testSameHitAreaForEveryToolbarAction() {
        XCTAssertEqual(InterfaceGlyph.toolbarHitWidth, 28)
        XCTAssertEqual((InterfaceGlyph.toolbarHitWidth - InterfaceGlyph.actionCanvas) / 2, 6)
    }
}
