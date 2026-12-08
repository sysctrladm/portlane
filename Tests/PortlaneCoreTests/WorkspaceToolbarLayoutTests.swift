import XCTest
@testable import PortlaneCore

final class WorkspaceToolbarLayoutTests: XCTestCase {
    func testDefaultAndWideSidebarUseSingleRow() {
        for width in [214.0, 230.0, 300.0, 420.0] {
            XCTAssertTrue(WorkspaceToolbarLayout.usesCompactRow(sidebarWidth: width))
        }
    }
    func testNarrowSidebarPreservesFilterWidth() {
        for width in [175.0, 200.0, 213.9, 0.0, -1.0] {
            XCTAssertFalse(WorkspaceToolbarLayout.usesCompactRow(sidebarWidth: width))
        }
    }
    func testNonFiniteWidthsUseSafeLayout() {
        XCTAssertFalse(WorkspaceToolbarLayout.usesCompactRow(sidebarWidth: .nan))
        XCTAssertFalse(WorkspaceToolbarLayout.usesCompactRow(sidebarWidth: .infinity))
    }
}
