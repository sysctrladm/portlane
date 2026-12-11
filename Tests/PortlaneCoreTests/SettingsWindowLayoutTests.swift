import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import XCTest
@testable import PortlaneCore

final class SettingsWindowLayoutTests: XCTestCase {
    func testContentSizeRemainsFixed() {
        XCTAssertEqual(SettingsWindowLayout.contentSize, CGSize(width: 780, height: 550))
    }
    func testTitlelessChromeLeavesRoomForAllElevenSettingsSections() {
        let bodyHeight = SettingsWindowLayout.contentSize.height - SettingsWindowLayout.headerHeight - SettingsWindowLayout.footerHeight - 2
        let navigationHeight = 11 * SettingsWindowLayout.navigationRowHeight + 10 * SettingsWindowLayout.navigationRowGap + 2 * SettingsWindowLayout.navigationInset
        XCTAssertGreaterThanOrEqual(bodyHeight, navigationHeight)
        XCTAssertEqual(SettingsWindowLayout.navigationInset + WorkspaceToolbarLayout.contentInset, WorkspaceToolbarLayout.popupInset)
    }
    func testCentersFullFrameOverWorkspace() {
        let parent = CGRect(x: 120, y: 80, width: 1160, height: 830)
        let size = CGSize(width: 780, height: 578)
        let result = SettingsWindowLayout.origin(for: size, over: parent)
        XCTAssertEqual(result, CGPoint(x: 310, y: 206))
    }
    func testRecenterAfterWorkspaceResizes() {
        let size = CGSize(width: 780, height: 578)
        let parent = CGRect(x: 120, y: 80, width: 1400, height: 900)
        XCTAssertEqual(SettingsWindowLayout.origin(for: size, over: parent), CGPoint(x: 430, y: 241))
    }
    func testCentersOnNegativeCoordinateDisplay() {
        let parent = CGRect(x: -1600, y: 100, width: 1100, height: 800)
        let screen = CGRect(x: -1920, y: 25, width: 1920, height: 1055)
        let result = SettingsWindowLayout.origin(for: CGSize(width: 780, height: 578), over: parent, visibleFrame: screen)
        XCTAssertEqual(result, CGPoint(x: -1440, y: 211))
    }
    func testKeepsFixedWindowReachableAtDisplayEdge() {
        let parent = CGRect(x: 850, y: 0, width: 750, height: 480)
        let screen = CGRect(x: 0, y: 25, width: 1280, height: 875)
        XCTAssertEqual(SettingsWindowLayout.origin(for: CGSize(width: 780, height: 578), over: parent, visibleFrame: screen), CGPoint(x: 500, y: 25))
    }
    func testSmallerWorkspaceDoesNotResizeSettings() {
        let parent = CGRect(x: 300, y: 300, width: 750, height: 480)
        XCTAssertEqual(SettingsWindowLayout.origin(for: CGSize(width: 780, height: 578), over: parent), CGPoint(x: 285, y: 251))
    }
}
