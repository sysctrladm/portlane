import Foundation
import XCTest
@testable import PortlaneCore

final class ScrollbackPreferenceTests: XCTestCase {
    func testApprovedChoicesAndDefault() {
        XCTAssertEqual(ScrollbackPreference.choices, [500, 1_000, 2_500, 5_000, 10_000])
        XCTAssertEqual(ScrollbackPreference.defaultLines, 5_000)
        XCTAssertEqual(ScrollbackPreference.maximumLines, 10_000)
        for lines in ScrollbackPreference.choices {
            XCTAssertEqual(ScrollbackPreference.normalized(lines), lines)
        }
    }
    func testMissingAndInvalidValuesUseBoundedDefault() {
        for lines in [nil, Int.min, -1, 0, 499, 1001, 9999] as [Int?] {
            XCTAssertEqual(ScrollbackPreference.normalized(lines), 5_000)
        }
    }
    func testPersistentPreferenceAndSessionSnapshot() throws {
        let name = "PortlaneScrollbackTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertEqual(ScrollbackPreference.read(from: defaults), 5_000)
        defaults.set(10_000, forKey: ScrollbackPreference.storageKey)
        let previousSession = ScrollbackPreference.read(from: defaults)
        defaults.set(1_000, forKey: ScrollbackPreference.storageKey)
        XCTAssertEqual(previousSession, 10_000)
        XCTAssertEqual(ScrollbackPreference.read(from: defaults), 1_000)
        let reopened = try XCTUnwrap(UserDefaults(suiteName: name))
        XCTAssertEqual(ScrollbackPreference.read(from: reopened), 1_000)
    }
    func testMalformedStoredValueFallsBack() throws {
        let name = "PortlaneScrollbackTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("invalid", forKey: ScrollbackPreference.storageKey)
        XCTAssertEqual(ScrollbackPreference.read(from: defaults), 5_000)
    }
    func testOldLimitsClampAndPersist() throws {
        let name = "PortlaneScrollbackTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        for old in [10_001, 25_000, 50_000, Int.max] {
            defaults.set(old, forKey: ScrollbackPreference.storageKey)
            XCTAssertEqual(ScrollbackPreference.read(from: defaults), 10_000)
            XCTAssertEqual(defaults.integer(forKey: ScrollbackPreference.storageKey), 10_000)
        }
    }
    func testExistingTenThousandPreferenceIsPreserved() throws {
        let name = "PortlaneScrollbackTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(10_000, forKey: ScrollbackPreference.storageKey)
        XCTAssertEqual(ScrollbackPreference.read(from: defaults), 10_000)
        XCTAssertEqual(defaults.integer(forKey: ScrollbackPreference.storageKey), 10_000)
    }
}
