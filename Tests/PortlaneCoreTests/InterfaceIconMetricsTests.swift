import XCTest
@testable import PortlaneCore

final class InterfaceIconMetricsTests: XCTestCase {
    func testWideSymbolFillsOpticalWidthAndCenters() throws {
        let rect = try XCTUnwrap(InterfaceIconMetrics.fittedRect(for: CGSize(width: 30, height: 15)))
        XCTAssertEqual(rect, CGRect(x: 1.5, y: 5.25, width: 15, height: 7.5))
    }
    func testTallSymbolFillsOpticalHeightAndCenters() throws {
        let rect = try XCTUnwrap(InterfaceIconMetrics.fittedRect(for: CGSize(width: 10, height: 20)))
        XCTAssertEqual(rect, CGRect(x: 5.5, y: 2, width: 7, height: 14))
    }
    func testInvalidSymbolSizesAreRejected() {
        for size in [CGSize.zero, CGSize(width: -1, height: 4), CGSize(width: CGFloat.nan, height: 4), CGSize(width: 4, height: CGFloat.infinity)] {
            XCTAssertNil(InterfaceIconMetrics.fittedRect(for: size))
        }
    }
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
