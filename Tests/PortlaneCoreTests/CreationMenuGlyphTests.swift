import XCTest
@testable import PortlaneCore

final class CreationMenuGlyphTests: XCTestCase {
    func testEveryIconMapsToAUniqueUpstreamName() {
        XCTAssertEqual(InterfaceGlyph.allCases.count, 44)
        XCTAssertEqual(Set(InterfaceGlyph.allCases.map(\.lucideName)).count, 44)
        for glyph in InterfaceGlyph.allCases {
            XCTAssertNotNil(glyph.lucideName.range(of: "^[a-z0-9]+(-[a-z0-9]+)*$", options: .regularExpression))
        }
    }
    func testEveryGlyphUsesSameCanvasIncludingBothFolderStatesAndArrows() {
        for glyph in InterfaceGlyph.allCases { XCTAssertEqual(glyph.canvas, 16, glyph.rawValue) }
        XCTAssertEqual(InterfaceGlyph.menuCanvas, 16)
        XCTAssertEqual(InterfaceGlyph.disclosureCanvas, 16)
        XCTAssertEqual(InterfaceGlyph.toolbarHitWidth, 28)
        XCTAssertEqual(InterfaceGlyph.labelSpacing, 8)
        XCTAssertEqual(InterfaceGlyph.folder.lucideName, "folder")
        XCTAssertEqual(InterfaceGlyph.folderOpen.lucideName, "folder-open")
    }
    func testSemanticMappingAndBothSplitDirections() {
        XCTAssertEqual(InterfaceGlyph.sshKey.lucideName, "key-square")
        XCTAssertEqual(InterfaceGlyph.download.lucideName, "download")
        XCTAssertEqual(InterfaceGlyph.lock.lucideName, "lock")
        XCTAssertEqual(InterfaceGlyph.terminal.lucideName, "square-terminal")
        XCTAssertEqual(InterfaceGlyph.server.lucideName, "server")
        XCTAssertEqual(InterfaceGlyph.refresh.lucideName, "refresh-cw")
        XCTAssertEqual(InterfaceGlyph.split.lucideName, "columns-2")
        XCTAssertEqual(InterfaceGlyph.splitDown.lucideName, "rows-2")
        XCTAssertEqual(InterfaceGlyph.close.lucideName, "x")
        XCTAssertEqual(InterfaceGlyph.closePane.lucideName, "square-x")
    }
}
