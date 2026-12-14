import XCTest
@testable import PortlaneCore
final class ComposerPolicyTests: XCTestCase {
    func testTabNavigation() {
        XCTAssertEqual(TabNavigation.index(count: 12, selected: 0, number: 9), 11)
        XCTAssertNil(TabNavigation.index(count: 2, selected: 0, number: 3))
        XCTAssertEqual(TabNavigation.adjacent(count: 3, selected: 2, forward: true), 0)
        XCTAssertEqual(TabNavigation.adjacent(count: 3, selected: 0, forward: false), 2)
        XCTAssertNil(TabNavigation.adjacent(count: 0, selected: nil, forward: true))
    }
    func testSafePayload() {
        XCTAssertEqual(ComposerPolicy.payload("uptime", execute: false), "uptime")
        XCTAssertNil(ComposerPolicy.payload("echo a\necho b", execute: false))
        XCTAssertEqual(ComposerPolicy.payload("echo a\r\necho b\n", execute: true), "echo a\recho b\r")
        XCTAssertNil(ComposerPolicy.payload("echo\u{1b}[2J", execute: true))
        XCTAssertNil(ComposerPolicy.payload("echo\tfoo", execute: true))
        XCTAssertNil(ComposerPolicy.payload(String(repeating: "a", count: ComposerPolicy.maximumBytes + 1), execute: true))
    }
    func testNewShortcutPreservesCustomization() throws {
        let data = try JSONEncoder().encode(["quickConnect": ShortcutBinding(key: "1")])
        let prefs = ShortcutPreferences(stored: String(decoding: data, as: UTF8.self))
        XCTAssertEqual(prefs.binding(for: .quickConnect), .init(key: "1"))
        XCTAssertTrue(prefs.binding(for: .tab1).isUnassigned)
        XCTAssertEqual(prefs.binding(for: .tab2), .init(key: "2"))
    }
}
