import XCTest
@testable import PortlaneCore

final class ConfigurationResetTests: XCTestCase {
    private func fixture() throws -> (UserDefaults, String, URL) {
        let name = "portlane-reset-tests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        return (defaults, name, dir)
    }
    func testResetOnlyAllowlistedKeysAndPrivateBackup() throws {
        let (defaults, name, dir) = try fixture()
        defer { defaults.removePersistentDomain(forName: name); try? FileManager.default.removeItem(at: dir) }
        for key in ConfigurationReset.keys { defaults.set("custom", forKey:key) }
        let protected = ["vaultLockMinutes", "vaultLockSleep", "vaultLockScreen", "deleteHostCredentials", "hostAddedOrder", "folderAddedOrder", "lastOpened", "unknownFutureKey"]
        for key in protected { defaults.set("preserve", forKey:key) }
        let dataFile = dir.appendingPathComponent("hosts.json")
        try Data("hosts".utf8).write(to: dataFile)
        let backup = try ConfigurationReset.perform(defaults: defaults, directory: dir)
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from:Data(contentsOf:backup),options:[],format:nil) as? [String:Any])
        let values = try XCTUnwrap(plist["preferences"] as? [String:String])
        XCTAssertEqual(Set(values.keys),Set(ConfigurationReset.keys))
        for key in ConfigurationReset.keys { XCTAssertNil(defaults.object(forKey:key)); XCTAssertEqual(values[key],"custom") }
        for key in protected { XCTAssertEqual(defaults.string(forKey:key),"preserve") }
        XCTAssertEqual(try Data(contentsOf:dataFile),Data("hosts".utf8))
        let attrs = try FileManager.default.attributesOfItem(atPath:backup.path)
        XCTAssertEqual((attrs[.posixPermissions] as? NSNumber)?.intValue,0o600)
    }
    func testBackupFailureLeavesPreferencesUnchanged() throws {
        let (defaults, name, dir) = try fixture()
        defer { defaults.removePersistentDomain(forName:name); try? FileManager.default.removeItem(at:dir) }
        defaults.set(10_000,forKey:ScrollbackPreference.storageKey)
        XCTAssertThrowsError(try ConfigurationReset.perform(defaults:defaults,directory:dir.appendingPathComponent("missing")))
        XCTAssertEqual(defaults.integer(forKey:ScrollbackPreference.storageKey),10_000)
    }
    func testRepeatedResetKeepsEarlierBackupAndDefaultScrollback() throws {
        let (defaults, name, dir) = try fixture()
        defer { defaults.removePersistentDomain(forName:name); try? FileManager.default.removeItem(at:dir) }
        defaults.set(10_000,forKey:ScrollbackPreference.storageKey)
        let first = try ConfigurationReset.perform(defaults:defaults,directory:dir)
        let original = try Data(contentsOf:first)
        defaults.set(500,forKey:ScrollbackPreference.storageKey)
        let second = try ConfigurationReset.perform(defaults:defaults,directory:dir)
        XCTAssertNotEqual(first,second)
        XCTAssertEqual(try Data(contentsOf:first),original)
        XCTAssertEqual(ScrollbackPreference.read(from:defaults),5_000)
    }
}
