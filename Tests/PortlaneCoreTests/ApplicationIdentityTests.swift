import Foundation
import XCTest
@testable import PortlaneCore

final class ApplicationIdentityTests: XCTestCase {
    private func withDomains(_ body: (UserDefaults, String, String) -> Void) {
        let prefix = "Portlane.IdentityTests.\(UUID().uuidString)"
        let source = prefix + ".old", destination = prefix + ".new"
        let defaults = UserDefaults(suiteName: destination)!
        defer {
            defaults.removePersistentDomain(forName: source)
            defaults.removePersistentDomain(forName: destination)
        }
        body(defaults, source, destination)
    }

    func testCopiesKnownPreferencesIncludingSecurityOptOutsAndWorkspaceState() {
        withDomains { defaults, source, destination in
            let old: [String: Any] = [
                "lightTheme": false, "accentColor": "54DFBB", "diagnosticEnabled": false,
                "vaultLockMinutes": 15, VaultAutoLockPreference.key: false,
                "deleteHostCredentials": false, ConfirmationPreferences.quitKey: false,
                ShortcutPreferences.storageKey: "{}", "hostAddedOrder": ["host-id"],
                "folderAddedOrder": ["folder-id"], "lastOpened": ["host-id": 123.0],
                WorkspaceWindowLayout.storageKey: [1160.0, 800.0], "serialDefaults": Data([1, 2, 3])
            ]
            defaults.setPersistentDomain(old, forName: source)
            XCTAssertEqual(ApplicationIdentity.migratePreferences(defaults: defaults, from: source, to: destination), old.count)
            let new = defaults.persistentDomain(forName: destination) ?? [:]
            for (key, value) in old { XCTAssertEqual(new[key] as? NSObject, value as? NSObject, key) }
            XCTAssertFalse(DiagnosticPreferences.enabled(defaults))
            XCTAssertFalse(VaultAutoLockPreference.enabled(defaults: defaults))
            XCTAssertEqual(defaults.integer(forKey: "vaultLockMinutes"), 15)
            XCTAssertEqual(defaults.persistentDomain(forName: source) as NSDictionary?, old as NSDictionary)
        }
    }

    func testDestinationWinsAndUnrelatedKeysAreNotImported() {
        withDomains { defaults, source, destination in
            defaults.setPersistentDomain(["lightTheme": false, "diagnosticEnabled": false, "unrelated": "old", "dockIcon": "obsolete"], forName: source)
            defaults.setPersistentDomain(["lightTheme": true, "newKey": "keep"], forName: destination)
            XCTAssertEqual(ApplicationIdentity.migratePreferences(defaults: defaults, from: source, to: destination), 1)
            let new = defaults.persistentDomain(forName: destination) ?? [:]
            XCTAssertEqual(new["lightTheme"] as? Bool, true)
            XCTAssertEqual(new["diagnosticEnabled"] as? Bool, false)
            XCTAssertEqual(new["newKey"] as? String, "keep")
            XCTAssertNil(new["unrelated"])
            XCTAssertNil(new["dockIcon"])
        }
    }

    func testMigrationIsOneTimeEvenAfterReset() {
        withDomains { defaults, source, destination in
            defaults.setPersistentDomain(["lightTheme": false], forName: source)
            XCTAssertEqual(ApplicationIdentity.migratePreferences(defaults: defaults, from: source, to: destination), 1)
            defaults.removeObject(forKey: "lightTheme")
            XCTAssertEqual(ApplicationIdentity.migratePreferences(defaults: defaults, from: source, to: destination), 0)
            XCTAssertNil(defaults.persistentDomain(forName: destination)?["lightTheme"])
            XCTAssertEqual(defaults.persistentDomain(forName: source)?["lightTheme"] as? Bool, false)
            XCTAssertFalse(ConfigurationReset.keys.contains(ApplicationIdentity.migrationKey))
        }
    }

    func testFreshInstallDoesNotImportLaterLegacyValues() {
        withDomains { defaults, source, destination in
            XCTAssertEqual(ApplicationIdentity.migratePreferences(defaults: defaults, from: source, to: destination), 0)
            XCTAssertEqual(defaults.persistentDomain(forName: destination)?[ApplicationIdentity.migrationKey] as? Bool, true)
            defaults.setPersistentDomain(["lightTheme": false], forName: source)
            XCTAssertEqual(ApplicationIdentity.migratePreferences(defaults: defaults, from: source, to: destination), 0)
            XCTAssertNil(defaults.persistentDomain(forName: destination)?["lightTheme"])
        }
    }

    func testLegacyAutoLockPreferencesRemainMigratable() {
        withDomains { defaults, source, destination in
            defaults.setPersistentDomain(["vaultLockSleep": false, "vaultLockScreen": false], forName: source)
            XCTAssertEqual(ApplicationIdentity.migratePreferences(defaults: defaults, from: source, to: destination), 2)
            VaultAutoLockPreference.migrate(defaults: defaults)
            XCTAssertFalse(VaultAutoLockPreference.enabled(defaults: defaults))
            XCTAssertNil(defaults.persistentDomain(forName: destination)?["vaultLockScreen"])
        }
    }
}
