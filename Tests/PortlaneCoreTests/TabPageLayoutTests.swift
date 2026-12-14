import XCTest
@testable import PortlaneCore

final class TabPageLayoutTests: XCTestCase {
    func testAllFitWithoutControls() {
        let layout = TabPageLayout(width: 450, naturalWidths: [100, 150, 200])
        XCTAssertFalse(layout.showsMenu); XCTAssertFalse(layout.showsArrows)
        XCTAssertEqual(layout.pages.map { $0.map(\.index) }, [[0, 1, 2]])
    }
    func testWholePagesAndSelection() {
        let layout = TabPageLayout(width: 420, naturalWidths: [110, 120, 105, 160, 100, 105])
        XCTAssertTrue(layout.showsMenu); XCTAssertTrue(layout.showsArrows)
        XCTAssertEqual(layout.pages.map { $0.map(\.index) }, [[0, 1, 2], [3, 4], [5]])
        XCTAssertEqual(layout.page(containing: 4), 1)
        XCTAssertEqual(layout.page(containing: 5), 2)
    }
    func testOversizedTabUsesWholePage() {
        let layout = TabPageLayout(width: 300, naturalWidths: [800, 100, 100])
        XCTAssertEqual(layout.pages[0], [.init(index: 0, width: 216)])
        XCTAssertEqual(layout.pages[1].map(\.index), [1, 2])
    }
    func testNarrowPanePrioritizesMenu() {
        let layout = TabPageLayout(width: 102, naturalWidths: [140, 140])
        XCTAssertTrue(layout.showsMenu); XCTAssertFalse(layout.showsArrows)
        XCTAssertTrue(layout.pages.isEmpty)
        let narrow = TabPageLayout(width: 145, naturalWidths: [140, 140])
        XCTAssertTrue(narrow.showsMenu); XCTAssertFalse(narrow.showsArrows)
        XCTAssertEqual(narrow.pages.map { $0.map(\.index) }, [[0], [1]])
    }
    func testEmptyAndInvalidWidth() {
        XCTAssertEqual(TabPageLayout(width: 500, naturalWidths: []).pages, [])
        XCTAssertEqual(TabPageLayout(width: .nan, naturalWidths: [100]).pages, [])
        XCTAssertEqual(TabPageLayout(width: 500, naturalWidths: [.nan]).pages.first?.first?.width, 88)
    }
    func testWidthsNeverExceedBudgetAndEveryTabAppearsExactlyOnce() {
        let widths: [CGFloat] = [120, 333, 88, 900, 144, 99, 190, 125]
        for width in stride(from: 116, through: 1200, by: 3) {
            let layout = TabPageLayout(width: CGFloat(width), naturalWidths: widths)
            let controls = (layout.showsArrows ? 2 : 0) + (layout.showsMenu ? 1 : 0)
            XCTAssertEqual(layout.pages.flatMap { $0.map(\.index) }, Array(widths.indices))
            for page in layout.pages {
                XCTAssertLessThanOrEqual(page.reduce(0) { $0 + $1.width } + CGFloat(controls) * TabPageLayout.controlWidth, CGFloat(width))
                XCTAssertTrue(page.allSatisfy { $0.width >= TabPageLayout.minimumTabWidth })
            }
        }
    }
}
