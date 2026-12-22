import XCTest
@testable import PortlaneCore

final class WorkspaceToolbarLayoutTests: XCTestCase {
    func testDefaultAndWideSidebarUseSingleRow() {
        for width in [230.0, 300.0, 420.0] {
            XCTAssertTrue(WorkspaceToolbarLayout.usesCompactRow(sidebarWidth: width))
        }
    }
    func testNarrowSidebarPreservesFilterWidth() {
        for width in [175.0, 200.0, 229.9, 0.0, -1.0] {
            XCTAssertFalse(WorkspaceToolbarLayout.usesCompactRow(sidebarWidth: width))
        }
    }
    func testSharedWorkspaceAlignment() {
        XCTAssertEqual(WorkspaceToolbarLayout.treeLeadingInset(depth: 0), 12)
        XCTAssertEqual(WorkspaceToolbarLayout.treeLeadingInset(depth: 1), 28)
        XCTAssertEqual(WorkspaceToolbarLayout.treeLeadingInset(depth: 2), 44)
        XCTAssertEqual(WorkspaceToolbarLayout.treeLeadingInset(depth: -1), 12)
        XCTAssertEqual(WorkspaceToolbarLayout.labelGap, 8)
        XCTAssertEqual(WorkspaceToolbarLayout.actionGap, 4)
        XCTAssertEqual(WorkspaceToolbarLayout.toolbarInset, 8)
        XCTAssertEqual(WorkspaceToolbarLayout.minimumCompactWidth, 230)
        XCTAssertEqual(WorkspaceToolbarLayout.rowHeight, InterfaceGlyph.toolbarHitWidth)
        XCTAssertEqual(WorkspaceToolbarLayout.footerHeight, 28)
        XCTAssertEqual(WorkspaceToolbarLayout.headerHeight, 32)
    }
    func testFooterSpacingAndPassiveStatusGeometry() {
        XCTAssertEqual(WorkspaceToolbarLayout.footerActionDividerSlot, WorkspaceToolbarLayout.actionGap)
        XCTAssertEqual(InterfaceGlyph.toolbarHitWidth + WorkspaceToolbarLayout.footerActionDividerSlot, 32)
        XCTAssertEqual(WorkspaceToolbarLayout.footerStatusGap, 8)
        XCTAssertEqual(InterfaceGlyph.connectionStatusDiameter, 6)
        XCTAssertEqual(WorkspaceToolbarLayout.footerStatusOpticalInset, 6)
        XCTAssertEqual(WorkspaceToolbarLayout.toolbarInset + WorkspaceToolbarLayout.footerStatusOpticalInset,
                       WorkspaceToolbarLayout.toolbarInset + InterfaceGlyph.controlInset)
        XCTAssertEqual(WorkspaceToolbarLayout.footerHeight, 28)
    }
    func testNonFiniteWidthsUseSafeLayout() {
        XCTAssertFalse(WorkspaceToolbarLayout.usesCompactRow(sidebarWidth: .nan))
        XCTAssertFalse(WorkspaceToolbarLayout.usesCompactRow(sidebarWidth: .infinity))
    }
}

// Regression coverage for the shared notification geometry.
extension WorkspaceToolbarLayoutTests {
    func testFloatingNotificationInsets() {
        XCTAssertEqual(WorkspaceToolbarLayout.floatingInset,10)
        XCTAssertEqual(WorkspaceToolbarLayout.floatingTrailingInset(scrollbarWidth:0),10)
        XCTAssertEqual(WorkspaceToolbarLayout.floatingTrailingInset(scrollbarWidth:15),21)
        XCTAssertEqual(WorkspaceToolbarLayout.floatingTrailingInset(scrollbarWidth:-1),10)
    }
}
