import XCTest
@testable import PortlaneCore

final class IconPreferenceTests: XCTestCase {
    func testAllLegacySelectionsAreRemovedWithoutChangingOtherPreferences() throws {
        let name = "portlane-icon-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("34C759", forKey: "accentColor")
        for icon in ["Graphite", "Titanium", "Keystone", "Onyx", "Silver Mint", "unknown"] {
            defaults.set(icon, forKey: IconPreference.legacyStorageKey)
            IconPreference.removeLegacySelection(defaults: defaults)
            XCTAssertNil(defaults.object(forKey: IconPreference.legacyStorageKey))
            XCTAssertEqual(defaults.string(forKey: "accentColor"), "34C759")
        }
        IconPreference.removeLegacySelection(defaults: defaults)
        XCTAssertNil(defaults.object(forKey: IconPreference.legacyStorageKey))
    }
}
