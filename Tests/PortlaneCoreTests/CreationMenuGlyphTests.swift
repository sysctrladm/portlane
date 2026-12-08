import XCTest
@testable import PortlaneCore

final class CreationMenuGlyphTests: XCTestCase {
    func testNativeCanvasDoesNotContainAnExtraPaddedToolbarSlot() {
        XCTAssertEqual(CreationMenuGlyph.menuCanvasSize, CGSize(width: 16, height: 16))
        XCTAssertEqual(CreationMenuGlyph.menuOpticalRect, CGRect(x: 0.5, y: 1, width: 15, height: 14))
    }

    func testAllGlyphsHaveSamePaintedBounds() {
        for glyph in CreationMenuGlyph.allCases {
            var minX = CGFloat.infinity, minY = CGFloat.infinity
            var maxX = -CGFloat.infinity, maxY = -CGFloat.infinity
            func include(_ rect: CGRect, stroke: CGFloat) {
                minX = min(minX, rect.minX - stroke); minY = min(minY, rect.minY - stroke)
                maxX = max(maxX, rect.maxX + stroke); maxY = max(maxY, rect.maxY + stroke)
            }
            for element in glyph.elements {
                switch element {
                case let .roundedRect(rect, _):
                    include(rect, stroke: CreationMenuGlyph.strokeWidth / 2)
                case let .polyline(points, _):
                    for p in points { include(CGRect(origin: p, size: .zero), stroke: CreationMenuGlyph.strokeWidth / 2) }
                case let .dot(center, radius):
                    include(CGRect(x: center.x-radius, y: center.y-radius, width: radius*2, height: radius*2), stroke: 0)
                }
            }
            XCTAssertEqual(minX, 0, accuracy: 0.0001, glyph.rawValue)
            XCTAssertEqual(minY, 0, accuracy: 0.0001, glyph.rawValue)
            XCTAssertEqual(maxX, 15, accuracy: 0.0001, glyph.rawValue)
            XCTAssertEqual(maxY, 14, accuracy: 0.0001, glyph.rawValue)
        }
    }

    func testServerUsesTwoSeparateHorizontalUnitsAndLeftIndicators() {
        let elements = CreationMenuGlyph.server.elements
        XCTAssertEqual(elements.count, 4)
        guard case let .roundedRect(top, _) = elements[0],
              case let .roundedRect(bottom, _) = elements[1],
              case let .dot(first, _) = elements[2],
              case let .dot(second, _) = elements[3] else { return XCTFail("Expected two server units and two dots") }
        XCTAssertEqual(top.size, bottom.size)
        XCTAssertGreaterThan(bottom.minY - top.maxY, CreationMenuGlyph.strokeWidth)
        XCTAssertTrue(top.contains(first)); XCTAssertTrue(bottom.contains(second))
        XCTAssertLessThan(first.x, top.midX); XCTAssertEqual(first.x, second.x)
        XCTAssertEqual(first.y, top.midY, accuracy: 0.0001)
        XCTAssertEqual(second.y, bottom.midY, accuracy: 0.0001)
    }
}
