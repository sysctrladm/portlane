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
        let protected = [VaultAutoLockPreference.policyKey, "vaultLockMinutes", "vaultLockSleep", "vaultLockScreen", VaultAutoLockPreference.masterKey, VaultAutoLockPreference.key, "deleteHostCredentials", "hostAddedOrder", "folderAddedOrder", "lastOpened", "unknownFutureKey"]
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

extension ConfigurationResetTests {
    private func encoded(_ values: [String: Any], version: Int = 1) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: ["formatVersion": version, "createdAt": Date(), "preferences": values], format: .xml, options: 0)
    }
    func testRestoreExistingBackupAndUndo() throws {
        let (defaults, name, dir) = try fixture()
        defer { defaults.removePersistentDomain(forName: name); try? FileManager.default.removeItem(at: dir) }
        defaults.set(250.0, forKey: "sidebarWidth")
        defaults.set("Emerald", forKey: "unknownFutureKey")
        defaults.set("34C759", forKey: "accentColor")
        defaults.set(true, forKey: "allowAgentForwarding")
        defaults.set(false, forKey: "confirmMultilinePaste")
        defaults.set(10_000, forKey: ScrollbackPreference.storageKey)
        defaults.set(15, forKey: "vaultLockMinutes")
        let backup = try ConfigurationReset.perform(defaults: defaults, directory: dir)
        defaults.set(18.0, forKey: "fontSize")
        let original = try Data(contentsOf: backup)
        let snapshot = try ConfigurationReset.read(backup)
        XCTAssertTrue(snapshot.enablesForwarding)
        XCTAssertTrue(snapshot.disablesPasteConfirmation)
        let undo = try ConfigurationReset.restore(snapshot, defaults: defaults, directory: dir)
        XCTAssertEqual(defaults.double(forKey: "sidebarWidth"), 250)
        XCTAssertEqual(defaults.string(forKey: "accentColor"), "34C759")
        XCTAssertNil(defaults.object(forKey: "fontSize"))
        XCTAssertEqual(defaults.integer(forKey: "vaultLockMinutes"), 15)
        XCTAssertEqual(defaults.string(forKey: "unknownFutureKey"), "Emerald")
        XCTAssertEqual(try Data(contentsOf: backup), original)
        XCTAssertTrue(undo.lastPathComponent.hasPrefix("preferences-before-restore-"))
        XCTAssertEqual((try FileManager.default.attributesOfItem(atPath: undo.path)[.posixPermissions] as? NSNumber)?.intValue, 0o600)
        _ = try ConfigurationReset.restore(ConfigurationReset.read(undo), defaults: defaults, directory: dir)
        XCTAssertEqual(defaults.double(forKey: "fontSize"), 18)
        XCTAssertNil(defaults.object(forKey: "sidebarWidth"))
    }
    func testRejectUnknownKeysAndInvalidValues() throws {
        for values: [String: Any] in [["vaultLockMinutes": 0], ["hostAddedOrder": []], ["sidebarWidth": -1], ["fontSize": "14"], ["lightTheme": 1], ["fontSize": true], ["diagnosticLevel": 100], ["serialDefaults": Data()], [ShortcutPreferences.storageKey: "invalid"], ["workspaceSort": "invalid"]] {
            XCTAssertThrowsError(try ConfigurationReset.decode(encoded(values)), "\(values.keys)")
        }
        XCTAssertThrowsError(try ConfigurationReset.decode(encoded([:], version: 2)))
        XCTAssertThrowsError(try ConfigurationReset.decode(Data(repeating: 0, count: ConfigurationReset.maximumBytes + 1)))
    }
    func testRestoreBackupFailureDoesNotMutateDefaults() throws {
        let (defaults, name, dir) = try fixture()
        defer { defaults.removePersistentDomain(forName: name); try? FileManager.default.removeItem(at: dir) }
        defaults.set(230.0, forKey: "sidebarWidth")
        let snapshot = try ConfigurationReset.decode(encoded(["sidebarWidth": 300.0]))
        XCTAssertThrowsError(try ConfigurationReset.restore(snapshot, defaults: defaults, directory: dir.appendingPathComponent("missing")))
        XCTAssertEqual(defaults.double(forKey: "sidebarWidth"), 230)
    }
    func testLegacyScrollbackAndSerialSettings() throws {
        let (defaults, name, dir) = try fixture()
        defer { defaults.removePersistentDomain(forName: name); try? FileManager.default.removeItem(at: dir) }
        var serial = SerialProfile(); serial.baud = 115200
        let snapshot = try ConfigurationReset.decode(encoded([ScrollbackPreference.storageKey: 50_000, "serialDefaults": JSONEncoder().encode(serial)]))
        _ = try ConfigurationReset.restore(snapshot, defaults: defaults, directory: dir)
        XCTAssertEqual(defaults.integer(forKey: ScrollbackPreference.storageKey), 10_000)
        XCTAssertEqual(try JSONDecoder().decode(SerialProfile.self, from: XCTUnwrap(defaults.data(forKey: "serialDefaults"))), serial)
    }
    func testRejectSymbolicLinkAndDirectoryBackup() throws {
        let (defaults, name, dir) = try fixture()
        defer { defaults.removePersistentDomain(forName: name); try? FileManager.default.removeItem(at: dir) }
        let backup = try ConfigurationReset.perform(defaults: defaults, directory: dir)
        let link = dir.appendingPathComponent("link.plist")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: backup)
        XCTAssertThrowsError(try ConfigurationReset.read(link))
        XCTAssertThrowsError(try ConfigurationReset.read(dir))
    }
}


extension ConfigurationResetTests {
    func testLegacyIconBackupRestoresOtherSettingsWithoutRestoringIcon() throws {
        let (defaults, name, dir) = try fixture()
        defer { defaults.removePersistentDomain(forName: name); try? FileManager.default.removeItem(at: dir) }
        for icon in ["Graphite", "Titanium", "Keystone", "Onyx", "Silver & Mint", "Original", "unknown"] {
            defaults.set(icon, forKey: IconPreference.legacyStorageKey)
            let snapshot = try ConfigurationReset.decode(encoded(["dockIcon": icon, "fontSize": 18.0]))
            XCTAssertEqual(snapshot.count, 1)
            let backup = try ConfigurationReset.restore(snapshot, defaults: defaults, directory: dir)
            XCTAssertNil(defaults.object(forKey: IconPreference.legacyStorageKey))
            XCTAssertEqual(defaults.double(forKey: "fontSize"), 18)
            let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: backup), options: [], format: nil) as? [String: Any])
            let preferences = try XCTUnwrap(plist["preferences"] as? [String: Any])
            XCTAssertNil(preferences["dockIcon"])
        }
    }
    func testInvalidLegacyIconTypesStillRejected() throws {
        for value: Any in [42, true, ["Onyx"], "Onyx\n"] {
            XCTAssertThrowsError(try ConfigurationReset.decode(encoded(["dockIcon": value])))
        }
    }
    func testResetClearsRetiredIconPreference() throws {
        let (defaults, name, dir) = try fixture()
        defer { defaults.removePersistentDomain(forName: name); try? FileManager.default.removeItem(at: dir) }
        defaults.set("Titanium", forKey: "dockIcon")
        _ = try ConfigurationReset.perform(defaults: defaults, directory: dir)
        XCTAssertNil(defaults.object(forKey: "dockIcon"))
    }
}
