import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import XCTest
@testable import PortlaneCore

final class WorkspaceWindowLayoutTests: XCTestCase {
    func testPersistsSizeAcrossDefaultsInstances() throws {
        let name = "Portlane.WindowSizeTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertEqual(WorkspaceWindowLayout.savedSize(in: defaults), CGSize(width: 1160, height: 800))
        WorkspaceWindowLayout.save(CGSize(width: 1350, height: 850), in: defaults)
        let reopened = try XCTUnwrap(UserDefaults(suiteName: name))
        XCTAssertEqual(WorkspaceWindowLayout.savedSize(in: reopened), CGSize(width: 1350, height: 850))
    }
    func testInvalidStoredSizeUsesDefaultAndInvalidSaveDoesNotOverwrite() throws {
        let name = "Portlane.WindowSizeTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(["bad", "value"], forKey: WorkspaceWindowLayout.storageKey)
        XCTAssertEqual(WorkspaceWindowLayout.savedSize(in: defaults), WorkspaceWindowLayout.defaultContentSize)
        WorkspaceWindowLayout.save(CGSize(width: 1000, height: 700), in: defaults)
        WorkspaceWindowLayout.save(CGSize(width: CGFloat.nan, height: 700), in: defaults)
        XCTAssertEqual(WorkspaceWindowLayout.savedSize(in: defaults), CGSize(width: 1000, height: 700))
        XCTAssertNil(WorkspaceWindowLayout.validated(CGSize(width: -1, height: 700)))
        XCTAssertNil(WorkspaceWindowLayout.validated(CGSize(width: 1000, height: CGFloat.infinity)))
    }
    func testMinimumSize() {
        XCTAssertEqual(WorkspaceWindowLayout.validated(CGSize(width: 500, height: 300)), CGSize(width: 750, height: 480))
    }
    func testRestoresDimensionsAndTopLeft() {
        let result = WorkspaceWindowLayout.restoredFrame(contentSize: CGSize(width: 1000, height: 600),
            currentFrame: CGRect(x: 100, y: 200, width: 900, height: 700), decoration: CGSize(width: 0, height: 28), visibleFrame: nil)
        XCTAssertEqual(result, CGRect(x: 100, y: 272, width: 1000, height: 628))
    }
    func testSmallerMonitorClampsFrame() {
        let result = WorkspaceWindowLayout.restoredFrame(contentSize: CGSize(width: 1800, height: 1200),
            currentFrame: CGRect(x: 400, y: 100, width: 1000, height: 800), decoration: CGSize(width: 0, height: 28),
            visibleFrame: CGRect(x: 0, y: 25, width: 1280, height: 800))
        XCTAssertEqual(result, CGRect(x: 0, y: 25, width: 1280, height: 800))
    }
    func testSecondaryDisplayWithNegativeCoordinates() {
        let result = WorkspaceWindowLayout.restoredFrame(contentSize: CGSize(width: 1000, height: 600),
            currentFrame: CGRect(x: -1600, y: 200, width: 900, height: 700), decoration: CGSize(width: 0, height: 28),
            visibleFrame: CGRect(x: -1920, y: 25, width: 1920, height: 1000))
        XCTAssertEqual(result, CGRect(x: -1600, y: 272, width: 1000, height: 628))
    }
    func testSmallScreenKeepsMinimumAndTitleBarVisible() {
        let result = WorkspaceWindowLayout.restoredFrame(contentSize: CGSize(width: 1000, height: 800),
            currentFrame: CGRect(x: 40, y: 30, width: 600, height: 400), decoration: CGSize(width: 0, height: 28),
            visibleFrame: CGRect(x: 0, y: 20, width: 600, height: 400))
        XCTAssertEqual(result, CGRect(x: 0, y: -88, width: 750, height: 508))
    }
}
