import XCTest
@testable import PortlaneCore

final class VaultAutoLockPreferenceTests: XCTestCase {
    func testMigrationPreservesEitherLegacyProtectionAndDoesNotOverrideNewChoice() {
        let name = "Portlane.VaultLock.Test." + UUID().uuidString
        let d = UserDefaults(suiteName: name)!
        defer {d.removePersistentDomain(forName: name)}
        d.set(true,forKey:"vaultLockSleep");d.set(false,forKey:"vaultLockScreen")
        VaultAutoLockPreference.migrate(defaults:d)
        XCTAssertTrue(VaultAutoLockPreference.enabled(defaults:d))
        XCTAssertNil(d.object(forKey:"vaultLockSleep"));XCTAssertNil(d.object(forKey:"vaultLockScreen"))
        d.set(false,forKey:VaultAutoLockPreference.key)
        VaultAutoLockPreference.migrate(defaults:d)
        XCTAssertFalse(VaultAutoLockPreference.enabled(defaults:d))
    }
    func testNewDefaultAndExplicitLegacyOptOut() {
        let name = "Portlane.VaultLock.Test." + UUID().uuidString
        let d = UserDefaults(suiteName:name)!
        defer {d.removePersistentDomain(forName:name)}
        XCTAssertTrue(VaultAutoLockPreference.enabled(defaults:d))
        d.set(false,forKey:"vaultLockScreen")
        VaultAutoLockPreference.migrate(defaults:d)
        XCTAssertFalse(VaultAutoLockPreference.enabled(defaults:d))
    }
    func testFreshInstallDefaultsOffAndRemainsOffAfterVaultCreation() {
        let name = "Portlane.VaultLock.Test." + UUID().uuidString
        let d = UserDefaults(suiteName: name)!
        defer { d.removePersistentDomain(forName: name) }
        VaultAutoLockPreference.migrate(defaults: d)
        XCTAssertFalse(VaultAutoLockPreference.autoLockEnabled(defaults: d))
        XCTAssertTrue(VaultAutoLockPreference.enabled(defaults: d))
        VaultAutoLockPreference.migrate(defaults: d, existingVault: true)
        XCTAssertFalse(VaultAutoLockPreference.shouldLockWithMac(defaults: d))
    }
    func testExistingVaultAndTimeoutChoicesMigrateWithoutWeakeningProtection() {
        let name = "Portlane.VaultLock.Test." + UUID().uuidString
        let d = UserDefaults(suiteName: name)!
        defer { d.removePersistentDomain(forName: name) }
        VaultAutoLockPreference.migrate(defaults: d, existingVault: true)
        XCTAssertTrue(VaultAutoLockPreference.shouldLockWithMac(defaults: d))
        d.removeObject(forKey: VaultAutoLockPreference.masterKey)
        d.set(false, forKey: VaultAutoLockPreference.key)
        d.set(5, forKey: "vaultLockMinutes")
        VaultAutoLockPreference.migrate(defaults: d, existingVault: true)
        XCTAssertTrue(VaultAutoLockPreference.autoLockEnabled(defaults: d))
        XCTAssertFalse(VaultAutoLockPreference.shouldLockWithMac(defaults: d))
        XCTAssertTrue(VaultAutoLockPreference.shouldLockForInactivity(defaults: d, lastInteraction: 10, now: 310))
    }
    func testMasterSwitchGatesBothTriggersWithoutLosingChoices() {
        let name = "Portlane.VaultLock.Test." + UUID().uuidString
        let d = UserDefaults(suiteName: name)!
        defer { d.removePersistentDomain(forName: name) }
        d.set(false, forKey: VaultAutoLockPreference.masterKey)
        d.set(true, forKey: VaultAutoLockPreference.key)
        d.set(5, forKey: "vaultLockMinutes")
        VaultAutoLockPreference.migrate(defaults: d, existingVault: true)
        XCTAssertFalse(VaultAutoLockPreference.shouldLockWithMac(defaults: d))
        XCTAssertFalse(VaultAutoLockPreference.shouldLockForInactivity(defaults: d, lastInteraction: 10, now: 310))
        XCTAssertEqual(d.integer(forKey: "vaultLockMinutes"), 5)
        XCTAssertTrue(VaultAutoLockPreference.enabled(defaults: d))
        d.set(true, forKey: VaultAutoLockPreference.masterKey)
        XCTAssertTrue(VaultAutoLockPreference.shouldLockWithMac(defaults: d))
        XCTAssertTrue(VaultAutoLockPreference.shouldLockForInactivity(defaults: d, lastInteraction: 10, now: 310))
    }
    func testInactivityBoundaryAndNever() {
        XCTAssertFalse(VaultAutoLockPreference.expired(minutes:5,lastInteraction:10,now:309.99))
        XCTAssertTrue(VaultAutoLockPreference.expired(minutes:5,lastInteraction:10,now:310))
        XCTAssertFalse(VaultAutoLockPreference.expired(minutes:0,lastInteraction:0,now:100000))
    }
    func testRemoveAllOrdinaryTrustPreservesProtectedEntries() {
        let text = "# comment\nserver ssh-ed25519 abc\n|1|hash|salt ssh-ed25519 def\n@revoked bad ssh-ed25519 ghi\n*.example ssh-ed25519 xyz\n@cert-authority ca ssh-ed25519 jkl\n"
        XCTAssertEqual(TrustedHosts.removingAllEditable(text),"# comment\n@revoked bad ssh-ed25519 ghi\n*.example ssh-ed25519 xyz\n@cert-authority ca ssh-ed25519 jkl\n")
    }
}
