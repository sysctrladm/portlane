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
        XCTAssertEqual(layout.pages.map { $0.map(\.index) }, [[0, 1, 2], [3, 4], [4, 5]])
        XCTAssertEqual(layout.page(containing: 4, preferred: 1), 1)
        XCTAssertEqual(layout.page(containing: 5), 2)
    }
    func testOversizedTabLeavesSpaceForAnother() {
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
    func testWidthsNeverExceedBudgetAndEveryTabAppears() {
        let widths: [CGFloat] = [120, 333, 88, 900, 144, 99, 190, 125]
        for width in stride(from: 116, through: 1200, by: 3) {
            let layout = TabPageLayout(width: CGFloat(width), naturalWidths: widths)
            let controls = (layout.showsArrows ? 2 : 0) + (layout.showsMenu ? 1 : 0)
            XCTAssertEqual(Set(layout.pages.flatMap { $0.map(\.index) }), Set(widths.indices))
            for page in layout.pages {
                XCTAssertLessThanOrEqual(page.reduce(0) { $0 + $1.width } + CGFloat(controls) * TabPageLayout.controlWidth, CGFloat(width))
                XCTAssertTrue(page.allSatisfy { $0.width >= TabPageLayout.minimumTabWidth })
            }
        }
    }
    func testLastPageBackfillsScreenshotScenario() {
        let layout = TabPageLayout(width: 415, naturalWidths: [175, 215, 175])
        XCTAssertEqual(layout.pages.map { $0.map(\.index) }, [[0, 1], [1, 2]])
        XCTAssertEqual(layout.page(containing: 2), 1)
        XCTAssertEqual(layout.page(startingAt: 1), 1)
        XCTAssertEqual(layout.page(containing: 1, preferred: 0), 0)
        XCTAssertEqual(layout.page(containing: 1, preferred: 1), 1)
    }
    func testStableAnchorAndDuplicateNames() {
        let a = UUID(), b = UUID(), c = UUID(), d = UUID()
        XCTAssertEqual(TabPageLayout.survivingAnchor(b, old: [a,b,c], new: [a,b,c,d]), b)
        XCTAssertEqual(TabPageLayout.survivingAnchor(b, old: [a,b,c], new: [a,c]), c)
        XCTAssertEqual(TabPageLayout.survivingAnchor(c, old: [a,b,c], new: [a,b]), b)
        XCTAssertEqual(TabPageLayout.menuTitles(["SSH", "SFTP", "SSH", "SSH (1)"]), ["SSH (2)", "SFTP", "SSH (3)", "SSH (1)"])
    }
    func testBalancedCompressionInsteadOfStarvingLastTab() {
        let layout = TabPageLayout(width: 451, naturalWidths: [175, 175, 260])
        XCTAssertFalse(layout.showsMenu)
        XCTAssertEqual(layout.pages[0].map(\.width), [151, 150, 150])
        XCTAssertEqual(layout.pages[0].reduce(0) { $0 + $1.width }, 451)
    }
    func testShortTitlesRemainNaturalAndLongTitlesShareSpace() {
        let layout = TabPageLayout(width: 421, naturalWidths: [100, 240, 300])
        XCTAssertEqual(layout.pages[0].map(\.width), [100, 161, 160])
        XCTAssertFalse(layout.showsArrows)
    }
    func testUnreadableThirdTabMovesToNextPage() {
        let layout = TabPageLayout(width: 419, naturalWidths: [175, 175, 260])
        XCTAssertEqual(layout.pages.map { $0.map(\.index) }, [[0, 1], [1, 2]])
        XCTAssertTrue(layout.showsMenu)
        for page in layout.pages {
            XCTAssertTrue(page.allSatisfy { $0.width >= TabPageLayout.readableTabWidth })
        }
    }
    func testReadableFloorAndFairAllocationAcrossWidths() {
        let natural: [CGFloat] = [96, 172, 310, 140, 620, 128, 150, 200]
        for width in 116...1000 {
            let layout = TabPageLayout(width: CGFloat(width), naturalWidths: natural)
            let controls = CGFloat((layout.showsArrows ? 2 : 0) + (layout.showsMenu ? 1 : 0)) * TabPageLayout.controlWidth
            let capacity = CGFloat(width) - controls
            for page in layout.pages {
                let totalNatural = page.reduce(CGFloat.zero) { $0 + natural[$1.index] }
                XCTAssertEqual(page.reduce(CGFloat.zero) { $0 + $1.width }, min(capacity, totalNatural))
                if page.count > 1 {
                    XCTAssertTrue(page.allSatisfy { $0.width >= min(natural[$0.index], TabPageLayout.readableTabWidth) })
                }
                let compressed = page.filter { $0.width < natural[$0.index] }.map(\.width)
                if let low = compressed.min(), let high = compressed.max() { XCTAssertLessThanOrEqual(high - low, 1) }
            }
        }
    }
    func testManyTabsAndChangingPaneWidths() {
        for count in [2, 3, 10, 100] {
            let widths = (0..<count).map { CGFloat(88 + ($0 * 73) % 800) }
            for width in stride(from: 116, through: 1500, by: 7) {
                let layout = TabPageLayout(width: CGFloat(width), naturalWidths: widths)
                let controls = CGFloat((layout.showsArrows ? 2 : 0) + (layout.showsMenu ? 1 : 0)) * TabPageLayout.controlWidth
                XCTAssertEqual(Set(layout.pages.flatMap { $0.map(\.index) }), Set(widths.indices))
                var previousStart = -1
                for page in layout.pages {
                    XCTAssertGreaterThan(page.first!.index, previousStart)
                    previousStart = page.first!.index
                    XCTAssertEqual(page.map(\.index), Array(page.first!.index...page.last!.index))
                    XCTAssertLessThanOrEqual(page.reduce(controls) { $0 + $1.width }, CGFloat(width))
                    XCTAssertTrue(page.allSatisfy { $0.width >= TabPageLayout.minimumTabWidth })
                }
                for i in widths.indices { XCTAssertTrue(layout.pages[layout.page(containing: i)].contains { $0.index == i }) }
            }
        }
    }
}
