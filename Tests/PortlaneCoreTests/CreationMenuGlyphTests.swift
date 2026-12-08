import XCTest
@testable import PortlaneCore

final class CreationMenuGlyphTests: XCTestCase {
    func testEveryIconHasFiniteClosedVectorCommandsOnNativeGrid() {
        for glyph in InterfaceGlyph.allCases {
            XCTAssertGreaterThan(glyph.commands.count, 1, glyph.rawValue)
            guard case .move = glyph.commands.first else { XCTFail("Missing start: \(glyph.rawValue)"); continue }
            var open = false
            for command in glyph.commands {
                let points: [CGPoint]
                switch command {
                case let .move(point):
                    XCTAssertFalse(open, glyph.rawValue); open = true; points = [point]
                case let .line(point):
                    XCTAssertTrue(open, glyph.rawValue); points = [point]
                case let .quad(a, b):
                    XCTAssertTrue(open, glyph.rawValue); points = [a,b]
                case let .cubic(a,b,c):
                    XCTAssertTrue(open, glyph.rawValue); points = [a,b,c]
                case .close:
                    XCTAssertTrue(open, glyph.rawValue); open = false; points = []
                }
                for point in points {
                    XCTAssertTrue(point.x.isFinite && point.y.isFinite, glyph.rawValue)
                    XCTAssertTrue((0...16).contains(point.x) && (0...16).contains(point.y), glyph.rawValue)
                }
            }
            XCTAssertFalse(open, glyph.rawValue)
        }
    }

    func testEveryGlyphUsesSameCanvasIncludingBothFolderStatesAndArrows() {
        for glyph in InterfaceGlyph.allCases { XCTAssertEqual(glyph.canvas, 16, glyph.rawValue) }
        XCTAssertEqual(InterfaceGlyph.menuCanvas, 16)
        XCTAssertEqual(InterfaceGlyph.disclosureCanvas, 16)
        XCTAssertEqual(InterfaceGlyph.toolbarHitWidth, 28)
        XCTAssertEqual(InterfaceGlyph.labelSpacing, 8)
        XCTAssertEqual(InterfaceGlyph.folder.codiconName, "folder")
        XCTAssertEqual(InterfaceGlyph.folderOpen.codiconName, "folder-opened")
        XCTAssertNotEqual(InterfaceGlyph.folder.commands, InterfaceGlyph.folderOpen.commands)
    }

    func testSemanticMappingAndBothSplitDirections() {
        XCTAssertEqual(Set(InterfaceGlyph.allCases.map(\.codiconName)).count, InterfaceGlyph.allCases.count)
        XCTAssertEqual(InterfaceGlyph.terminal.codiconName, "terminal")
        XCTAssertEqual(InterfaceGlyph.server.codiconName, "server")
        XCTAssertEqual(InterfaceGlyph.refresh.codiconName, "refresh")
        XCTAssertEqual(InterfaceGlyph.split.codiconName, "split-horizontal")
        XCTAssertEqual(InterfaceGlyph.splitDown.codiconName, "split-vertical")
        XCTAssertNotEqual(InterfaceGlyph.split.commands, InterfaceGlyph.splitDown.commands)
        XCTAssertNotEqual(InterfaceGlyph.closePane.commands, InterfaceGlyph.close.commands)
    }
}
