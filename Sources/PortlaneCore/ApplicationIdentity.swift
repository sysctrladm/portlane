import Foundation

/// Application identity, not a cryptographic identifier or storage path.
public enum ApplicationIdentity {
    public static let bundleIdentifier = "ir.rootprompt.portlane"
    public static let legacyBundleIdentifier = "com.portlane.client"
    public static let migrationKey = "bundleIdentifierMigration.v1"

    /// Resettable preferences plus local workspace and vault settings which
    /// intentionally aren't part of configuration reset/export.
    public static let migratedKeys = Set(ConfigurationReset.keys + [
        WorkspaceWindowLayout.storageKey, "hostAddedOrder", "folderAddedOrder", "lastOpened",
        VaultAutoLockPreference.policyKey, "vaultLockMinutes", VaultAutoLockPreference.masterKey, VaultAutoLockPreference.key, "vaultLockSleep", "vaultLockScreen",
        "deleteHostCredentials"
    ])

    /// Run before app views, settings or vault objects are constructed. Read only
    /// persistent app domains, never registered defaults or global settings.
    /// Keep the old domain untouched and preserve explicit destination values.
    @discardableResult
    public static func migratePreferences(defaults: UserDefaults = .standard,
                                          from source: String = legacyBundleIdentifier,
                                          to destination: String = bundleIdentifier) -> Int {
        guard source != destination else { return 0 }
        var current = defaults.persistentDomain(forName: destination) ?? [:]
        guard current[migrationKey] as? Bool != true else { return 0 }
        let old = defaults.persistentDomain(forName: source) ?? [:]
        var copied = 0
        for key in migratedKeys where current[key] == nil {
            if let value = old[key] {
                current[key] = value
                copied += 1
            }
        }
        // Commit the merged domain and marker together. The marker is not a
        // resettable preference: a reset must not resurrect old settings.
        current[migrationKey] = true
        defaults.setPersistentDomain(current, forName: destination)
        return copied
    }
}
