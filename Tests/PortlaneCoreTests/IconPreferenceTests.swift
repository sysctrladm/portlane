import XCTest
@testable import PortlaneCore

final class IconPreferenceTests: XCTestCase {
    func testFourChoicesAndStableResources() {
        XCTAssertEqual(IconPreference.allCases.map(\.rawValue), ["Graphite", "Titanium", "Keystone", "Onyx"])
        XCTAssertEqual(IconPreference.allCases.map(\.resourceName), ["GraphitePro", "SilverMint", "AppIcon", "Onyx"])
        XCTAssertEqual(IconPreference.defaultIcon, .keystone)
    }
    func testMigrateRetainedIcons() {
        XCTAssertEqual(IconPreference.resolve("Graphite Pro"), .graphite)
        XCTAssertEqual(IconPreference.resolve("Silver & Mint"), .titanium)
        XCTAssertEqual(IconPreference.resolve("Silver Mint"), .titanium)
        XCTAssertEqual(IconPreference.resolve("Command Key"), .keystone)
        for icon in IconPreference.allCases { XCTAssertEqual(IconPreference.resolve(icon.rawValue), icon) }
    }
    func testOnyxSelectionRoundTrip() {
        XCTAssertEqual(IconPreference.resolve("Onyx"), .onyx)
        XCTAssertEqual(IconPreference.onyx.resourceName, "Onyx")
        XCTAssertEqual(IconPreference.defaultIcon, .keystone)
    }
    func testRemovedOrUnknownIconsFallBack() {
        for name in ["Original", "Prompt", "Workspace", "unknown", ""] {
            XCTAssertEqual(IconPreference.resolve(name), .keystone)
        }
        XCTAssertEqual(IconPreference.resolve(nil), .keystone)
    }
}
