import XCTest
@testable import PortlaneCore

final class VaultAutoLockPreferenceTests: XCTestCase {
    private func withDefaults(_ body: (UserDefaults) -> Void) {
        let name = UUID().uuidString
        let d = UserDefaults(suiteName: name)!
        defer { d.removePersistentDomain(forName: name) }
        body(d)
    }
    func testDefaultAndOrder() {
        withDefaults { d in
            VaultAutoLockPreference.migrate(defaults: d, existingVault: true)
            XCTAssertEqual(VaultAutoLockPreference.policy(defaults: d), .appRestart)
            XCTAssertEqual(VaultLockPolicy.allCases.map(\.title), ["After 1 Minute", "After 5 Minutes", "After 15 Minutes", "After 30 Minutes", "After 1 Hour", "On Screen Lock", "On App Restart"])
        }
    }
    func testExclusiveTriggersAndBoundaries() {
        withDefaults { d in
            for policy in VaultLockPolicy.allCases {
                d.set(policy.rawValue, forKey: VaultAutoLockPreference.policyKey)
                XCTAssertEqual(VaultAutoLockPreference.shouldLockWithMac(defaults: d), policy == .screenLock)
                let boundary = Double(policy.minutes ?? 1000) * 60
                XCTAssertFalse(VaultAutoLockPreference.shouldLockForInactivity(defaults: d, lastInteraction: 0, now: boundary - 0.01))
                XCTAssertEqual(VaultAutoLockPreference.shouldLockForInactivity(defaults: d, lastInteraction: 0, now: boundary), policy.minutes != nil)
            }
        }
    }
    func testMigrationAndPersistence() {
        withDefaults { d in
            d.set(true, forKey: VaultAutoLockPreference.masterKey)
            d.set(true, forKey: VaultAutoLockPreference.key)
            d.set(240, forKey: "vaultLockMinutes")
            VaultAutoLockPreference.migrate(defaults: d)
            XCTAssertEqual(VaultAutoLockPreference.policy(defaults: d), .oneHour)
            XCTAssertNil(d.object(forKey: "vaultLockMinutes"))
            d.set(VaultLockPolicy.appRestart.rawValue, forKey: VaultAutoLockPreference.policyKey)
            VaultAutoLockPreference.migrate(defaults: d)
            XCTAssertEqual(VaultAutoLockPreference.policy(defaults: d), .appRestart)
        }
    }
    func testDisabledLegacyAndScreenLock() {
        withDefaults { d in
            d.set(false, forKey: VaultAutoLockPreference.masterKey)
            d.set(true, forKey: VaultAutoLockPreference.key)
            XCTAssertEqual(VaultAutoLockPreference.policy(defaults: d), .appRestart)
            d.set(true, forKey: VaultAutoLockPreference.masterKey)
            XCTAssertEqual(VaultAutoLockPreference.policy(defaults: d), .screenLock)
        }
    }
    func testRemoveAllOrdinaryTrustPreservesProtectedEntries() {
        let text = "# comment\nserver ssh-ed25519 abc\n|1|hash|salt ssh-ed25519 def\n@revoked bad ssh-ed25519 ghi\n*.example ssh-ed25519 xyz\n@cert-authority ca ssh-ed25519 jkl\n"
        XCTAssertEqual(TrustedHosts.removingAllEditable(text),"# comment\n@revoked bad ssh-ed25519 ghi\n*.example ssh-ed25519 xyz\n@cert-authority ca ssh-ed25519 jkl\n")
    }
}
