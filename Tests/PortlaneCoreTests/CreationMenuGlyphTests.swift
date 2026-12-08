import XCTest
@testable import PortlaneCore

final class CreationMenuGlyphTests: XCTestCase {
    func testEveryIconHasFiniteNonEmptyVectorCommands() {
        for glyph in InterfaceGlyph.allCases {
            XCTAssertGreaterThan(glyph.commands.count, 1, glyph.rawValue)
            guard case .move = glyph.commands.first else { XCTFail("Missing start: \(glyph.rawValue)"); continue }
            for command in glyph.commands {
                let points: [CGPoint]
                switch command {
                case let .move(point), let .line(point): points = [point]
                case let .quad(a, b): points = [a,b]
                case let .cubic(a,b,c): points = [a,b,c]
                case .close: points = []
                }
                for point in points {
                    XCTAssertTrue(point.x.isFinite && point.y.isFinite, glyph.rawValue)
                    XCTAssertTrue((0...24).contains(point.x) && (0...24).contains(point.y), glyph.rawValue)
                }
            }
        }
    }

    func testAllActionGlyphsShareSizeAndStrokeIncludingBothFolderStates() {
        for glyph in InterfaceGlyph.allCases where !glyph.isDisclosure {
            XCTAssertEqual(glyph.canvas, 18)
            XCTAssertEqual(glyph.stroke, 1.5)
            XCTAssertEqual(glyph.paintedSpan, 16)
        }
        XCTAssertEqual(InterfaceGlyph.menuCanvas, InterfaceGlyph.actionCanvas)
        XCTAssertEqual(InterfaceGlyph.folder.canvas, InterfaceGlyph.folderOpen.canvas)
        XCTAssertNotEqual(InterfaceGlyph.folder.commands, InterfaceGlyph.folderOpen.commands)
    }

    func testServerUsesTwoSeparateHorizontalUnitsAndLeftIndicators() {
        let commands = InterfaceGlyph.server.commands
        let starts = commands.compactMap { command -> CGPoint? in
            guard case let .move(p) = command else { return nil }; return p
        }
        XCTAssertEqual(starts, [CGPoint(x:4,y:2),CGPoint(x:4,y:14),CGPoint(x:6,y:6),CGPoint(x:6,y:18)])
        XCTAssertEqual(commands.filter { $0 == .close }.count, 2)
    }

    func testCreationAndWorkspaceShareExactGlyphs() {
        for glyph in [InterfaceGlyph.terminal, .server, .folder, .folderOpen, .serial] {
            XCTAssertEqual(glyph.canvas, InterfaceGlyph.menuCanvas)
        }
        XCTAssertEqual(InterfaceGlyph.toolbarHitWidth, 28)
        XCTAssertEqual(InterfaceGlyph.labelSpacing, 8)
    }
}
