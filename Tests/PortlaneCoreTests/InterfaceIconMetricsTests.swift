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
    private func bounds(_ glyph: InterfaceGlyph) -> CGRect {
        let p = glyph.commands.flatMap { command -> [CGPoint] in
            switch command {
            case let .move(p), let .line(p): return [p]
            case let .quad(a,b): return [a,b]
            case let .cubic(a,b,c): return [a,b,c]
            case .close: return []
            }
        }
        let xs = p.map(\.x), ys = p.map(\.y)
        return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }

    func testDisclosureArtworkIsCompactInsideStandardSlot() {
        for glyph in InterfaceGlyph.allCases where glyph.isDisclosure {
            let b = bounds(glyph)
            XCTAssertEqual(glyph.canvas, 16)
            XCTAssertLessThanOrEqual(max(b.width, b.height), 10.1)
            XCTAssertLessThanOrEqual(min(b.width, b.height), 5.4)
            XCTAssertLessThan(abs(b.midX - 8), 0.6)
            XCTAssertLessThan(abs(b.midY - 8), 0.6)
        }
    }

    func testDisclosureDirectionsPreserveNativeProportions() {
        let up = bounds(.chevronUp), down = bounds(.chevronDown)
        let left = bounds(.chevronLeft), right = bounds(.chevronRight)
        XCTAssertEqual(up.width, down.width, accuracy: 0.06)
        XCTAssertEqual(up.height, down.height, accuracy: 0.06)
        XCTAssertEqual(left.width, right.width, accuracy: 0.06)
        XCTAssertEqual(left.height, right.height, accuracy: 0.06)
        XCTAssertEqual(up.width, left.height, accuracy: 0.06)
        XCTAssertEqual(up.height, left.width, accuracy: 0.06)
    }

    func testFolderAndTerminalUseOriginalNativeGeometryWithoutInflation() {
        let folder = bounds(.folder), open = bounds(.folderOpen), terminal = bounds(.terminal)
        XCTAssertEqual(folder.width, terminal.width, accuracy: 0.06)
        XCTAssertEqual(folder.height, open.height, accuracy: 0.06)
        XCTAssertLessThan(folder.height, terminal.height)
        XCTAssertLessThan(bounds(.chevronRight).height, folder.height)
    }
}
