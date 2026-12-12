import Foundation
public enum VaultAutoLockPreference {
    public static let key = "vaultLockMac"
    public static let masterKey = "vaultAutoLockEnabled"
    public static func migrate(defaults: UserDefaults = .standard, existingVault: Bool = false) {
        let old = ["vaultLockSleep", "vaultLockScreen"]
        let hasLegacy = old.contains { defaults.object(forKey: $0) != nil }
        let hasMacChoice = defaults.object(forKey: key) != nil || hasLegacy
        let macLock = defaults.object(forKey: key) as? Bool ?? (hasLegacy ? old.contains { defaults.bool(forKey: $0) } : true)
        // A previous installation with an existing vault used Mac locking by
        // default, even before a value was written. Preserve effective behavior.
        // A fresh installation has no master preference and no active protection.
        if defaults.object(forKey: masterKey) == nil {
            let previouslyProtected = defaults.integer(forKey: "vaultLockMinutes") > 0 || ((existingVault || hasMacChoice) && macLock)
            defaults.set(previouslyProtected, forKey: masterKey)
        }
        if defaults.object(forKey: key) == nil {
            defaults.set(macLock, forKey: key)
            old.forEach { defaults.removeObject(forKey: $0) }
        }
    }
    public static func autoLockEnabled(defaults: UserDefaults = .standard) -> Bool { defaults.object(forKey: masterKey) as? Bool ?? false }
    /// Saved Mac-lock choice, independent of the master switch.
    public static func enabled(defaults: UserDefaults = .standard) -> Bool { defaults.object(forKey: key) as? Bool ?? true }
    public static func shouldLockWithMac(defaults: UserDefaults = .standard) -> Bool { autoLockEnabled(defaults: defaults) && enabled(defaults: defaults) }
    public static func shouldLockForInactivity(defaults: UserDefaults = .standard, lastInteraction: TimeInterval, now: TimeInterval) -> Bool {
        autoLockEnabled(defaults: defaults) && expired(minutes: defaults.integer(forKey: "vaultLockMinutes"), lastInteraction: lastInteraction, now: now)
    }
    public static func expired(minutes: Int, lastInteraction: TimeInterval, now: TimeInterval) -> Bool { minutes > 0 && now - lastInteraction >= Double(minutes) * 60 }
}
