import XCTest
@testable import PortlaneCore

final class ScriptsPanelLayoutTests: XCTestCase {
    func testDefaultIsOneThird() {
        XCTAssertEqual(ScriptsPanelLayout.panelHeight(totalHeight: 600, fraction: ScriptsPanelLayout.defaultFraction, expanded: true), 200, accuracy: 0.0001)
    }
    func testCollapseKeepsOnlyHeader() {
        let fraction = 0.42
        XCTAssertEqual(ScriptsPanelLayout.panelHeight(totalHeight: 600, fraction: fraction, expanded: false), 34)
        XCTAssertEqual(ScriptsPanelLayout.panelHeight(totalHeight: 600, fraction: fraction, expanded: true), 252, accuracy: 0.0001)
    }
    func testWindowResizePreservesFraction() {
        for total in [452.0, 600, 900] {
            XCTAssertEqual(ScriptsPanelLayout.panelHeight(totalHeight: total, fraction: 0.4, expanded: true) / total, 0.4, accuracy: 0.0001)
        }
    }
    func testDragDirectionAndOrigin() {
        XCTAssertEqual(ScriptsPanelLayout.resizedFraction(totalHeight: 600, fraction: 1.0/3, translation: -40), 0.4, accuracy: 0.0001)
        XCTAssertEqual(ScriptsPanelLayout.resizedFraction(totalHeight: 600, fraction: 1.0/3, translation: 50), 0.25, accuracy: 0.0001)
        XCTAssertEqual(ScriptsPanelLayout.resizedFraction(totalHeight: 600, fraction: 0.4, translation: 0), 0.4)
    }
    func testDragAndStoredPreferenceBounds() {
        XCTAssertEqual(ScriptsPanelLayout.resizedFraction(totalHeight: 600, fraction: 0.3, translation: -1000), 0.5)
        XCTAssertEqual(ScriptsPanelLayout.resizedFraction(totalHeight: 600, fraction: 0.3, translation: 1000), 0.2)
        XCTAssertEqual(ScriptsPanelLayout.panelHeight(totalHeight: 600, fraction: -1, expanded: true), 120)
        XCTAssertEqual(ScriptsPanelLayout.panelHeight(totalHeight: 600, fraction: 9, expanded: true), 300)
    }
    func testInvalidPreferencesAndGeometry() {
        XCTAssertEqual(ScriptsPanelLayout.normalizedFraction(.nan), ScriptsPanelLayout.defaultFraction)
        XCTAssertEqual(ScriptsPanelLayout.normalizedFraction(.infinity), ScriptsPanelLayout.defaultFraction)
        XCTAssertEqual(ScriptsPanelLayout.resizedFraction(totalHeight: 0, fraction: 0.4, translation: -10), 0.4)
        XCTAssertEqual(ScriptsPanelLayout.resizedFraction(totalHeight: 600, fraction: 0.4, translation: .nan), 0.4)
        XCTAssertEqual(ScriptsPanelLayout.panelHeight(totalHeight: .nan, fraction: 0.4, expanded: true), 0)
        XCTAssertEqual(ScriptsPanelLayout.panelHeight(totalHeight: 20, fraction: 0.4, expanded: false), 20)
        XCTAssertEqual(ScriptsPanelLayout.panelHeight(totalHeight: 20, fraction: 0.4, expanded: true), 20)
    }
}
