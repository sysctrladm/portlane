import XCTest
@testable import PortlaneCore

final class ShortcutPreferencesTests: XCTestCase {
    func testDefaultsAreValidUniqueAndPreserveExistingAssignments() {
        let prefs = ShortcutPreferences()
        XCTAssertEqual(ShortcutAction.allCases.count, 25)
        let bindings = ShortcutAction.allCases.map { prefs.binding(for: $0) }
        XCTAssertEqual(Set(bindings).count, bindings.count)
        XCTAssertTrue(bindings.allSatisfy { $0.validationError == nil })
        XCTAssertEqual(prefs.binding(for: .settings), .init(key: ","))
        XCTAssertEqual(prefs.binding(for: .newConnection), .init(key: "n", shift: true))
        XCTAssertEqual(prefs.binding(for: .upload), .init(key: "u", shift: true))
        XCTAssertEqual(prefs.binding(for: .hiddenFiles), .init(key: ".", shift: true))
        XCTAssertEqual(prefs.customizedCount, 0)
    }
    func testNewHiddenFilesShortcutPreservesOlderCustomAssignment() throws {
        let previous: [String: ShortcutBinding] = ["quickConnect": .init(key: ".", shift: true), "upload": .unassigned]
        let stored = String(decoding: try JSONEncoder().encode(previous), as: UTF8.self)
        var prefs = ShortcutPreferences(stored: stored)
        XCTAssertEqual(prefs.binding(for: .quickConnect), .init(key: ".", shift: true))
        XCTAssertTrue(prefs.binding(for: .upload).isUnassigned)
        XCTAssertTrue(prefs.binding(for: .hiddenFiles).isUnassigned)
        XCTAssertEqual(ShortcutPreferences(stored: prefs.stored), prefs)
        XCTAssertFalse(prefs.restore(.hiddenFiles))
        XCTAssertTrue(prefs.restore(.hiddenFiles, reassign: true))
        XCTAssertTrue(prefs.binding(for: .quickConnect).isUnassigned)
        XCTAssertEqual(prefs.binding(for: .hiddenFiles), .init(key: ".", shift: true))
    }

    func testLockShortcutPreservesExistingCustomAssignment() throws {
        let previous = ["quickConnect": ShortcutBinding(key: "l", shift: true)]
        let prefs = ShortcutPreferences(stored: String(decoding: try JSONEncoder().encode(previous), as: UTF8.self))
        XCTAssertEqual(prefs.binding(for: .quickConnect), .init(key: "l", shift: true))
        XCTAssertTrue(prefs.binding(for: .lockVault).isUnassigned)
        XCTAssertEqual(ShortcutPreferences().binding(for: .lockVault), .init(key: "l", shift: true))
    }
    func testDuplicateTabShortcutPreservesExistingCustomAssignment() throws {
        let binding = ShortcutAction.duplicateTab.defaultBinding
        let previous = ["quickConnect": binding]
        let prefs = ShortcutPreferences(stored: String(decoding: try JSONEncoder().encode(previous), as: UTF8.self))
        XCTAssertEqual(prefs.binding(for: .quickConnect), binding)
        XCTAssertTrue(prefs.binding(for: .duplicateTab).isUnassigned)
        XCTAssertEqual(ShortcutPreferences(stored: prefs.stored), prefs)
    }
    func testPersistenceAndUnassign() {
        var prefs = ShortcutPreferences()
        XCTAssertTrue(prefs.assign(.init(key: "k", option: true), to: .quickConnect))
        XCTAssertTrue(prefs.assign(.unassigned, to: .upload))
        let decoded = ShortcutPreferences(stored: prefs.stored)
        XCTAssertEqual(decoded, prefs)
        XCTAssertEqual(decoded.customizedCount, 2)
        XCTAssertTrue(decoded.binding(for: .upload).isUnassigned)
    }
    func testConflictRequiresExplicitReassignment() {
        var prefs = ShortcutPreferences()
        let original = prefs
        XCTAssertEqual(prefs.conflict(for: .init(key: "t"), excluding: .quickConnect), .localTerminal)
        XCTAssertFalse(prefs.assign(.init(key: "t"), to: .quickConnect))
        XCTAssertEqual(prefs, original)
        XCTAssertTrue(prefs.assign(.init(key: "t"), to: .quickConnect, reassign: true))
        XCTAssertTrue(prefs.binding(for: .localTerminal).isUnassigned)
        XCTAssertEqual(prefs.binding(for: .quickConnect), .init(key: "t"))
    }
    func testIndividualRestoreOnlyChangesTarget() {
        var prefs = ShortcutPreferences()
        XCTAssertTrue(prefs.assign(.init(key: "k", option: true), to: .quickConnect))
        XCTAssertTrue(prefs.assign(.unassigned, to: .upload))
        XCTAssertTrue(prefs.restore(.quickConnect))
        XCTAssertFalse(prefs.isCustomized(.quickConnect))
        XCTAssertTrue(prefs.binding(for: .upload).isUnassigned)
        XCTAssertEqual(prefs.customizedCount, 1)
    }
    func testRestoreConflictAndRestoreAll() {
        var prefs = ShortcutPreferences()
        XCTAssertTrue(prefs.assign(.init(key: "t"), to: .quickConnect, reassign: true))
        XCTAssertFalse(prefs.restore(.localTerminal))
        XCTAssertTrue(prefs.restore(.localTerminal, reassign: true))
        XCTAssertTrue(prefs.binding(for: .quickConnect).isUnassigned)
        XCTAssertEqual(prefs.binding(for: .localTerminal), .init(key: "t"))
        prefs.restoreAll()
        XCTAssertEqual(prefs, ShortcutPreferences())
    }
    func testTerminalAndReservedKeysCannotBeAssigned() {
        var prefs = ShortcutPreferences()
        for key in ["c", "d", "z", "l", "r", "a", "e"] {
            XCTAssertFalse(prefs.assign(.init(key: key, command: false, control: true), to: .quickConnect))
        }
        XCTAssertFalse(prefs.assign(.init(key: "f1", command: false), to: .quickConnect))
        XCTAssertFalse(prefs.assign(.init(key: "x", command: false, option: true), to: .quickConnect))
        XCTAssertFalse(prefs.assign(.init(key: "q"), to: .quickConnect))
        XCTAssertFalse(prefs.assign(.init(key: "c"), to: .quickConnect))
        XCTAssertFalse(prefs.assign(.init(key: "4", shift: true), to: .quickConnect))
        XCTAssertEqual(prefs.customizedCount, 0)
    }
    func testCaptureNormalizationAndUnsupportedKeys() {
        XCTAssertEqual(ShortcutBinding.recorded(characters: "K", command: true, shift: true, option: false, control: false), .init(key: "k", shift: true))
        XCTAssertEqual(ShortcutBinding.recorded(characters: "!", command: true, shift: true, option: false, control: false), .init(key: "1", shift: true))
        XCTAssertEqual(ShortcutBinding.recorded(characters: "\u{F704}", command: true, shift: false, option: false, control: false).functionNumber, 1)
        XCTAssertNotNil(ShortcutBinding.recorded(characters: "", command: false, shift: false, option: false, control: false).validationError)
        XCTAssertNotNil(ShortcutBinding(key: "\n").validationError)
    }
    func testCorruptOrConflictingPreferencesFallBackToDefaults() throws {
        let encode: ([String: ShortcutBinding]) throws -> String = { values in
            String(decoding: try JSONEncoder().encode(values), as: UTF8.self)
        }
        XCTAssertEqual(ShortcutPreferences(stored: "broken"), ShortcutPreferences())
        XCTAssertEqual(ShortcutPreferences(stored: try encode(["quickConnect": .init(key: "t")])), ShortcutPreferences())
        XCTAssertEqual(ShortcutPreferences(stored: try encode(["quickConnect": .init(key: "c", command: false, control: true)])), ShortcutPreferences())
    }
}
