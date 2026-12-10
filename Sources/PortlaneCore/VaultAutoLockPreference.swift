import Foundation
public enum VaultAutoLockPreference {
    public static let key = "vaultLockMac"
    public static func migrate(defaults: UserDefaults = .standard) {
        guard defaults.object(forKey: key) == nil else { return }
        let old = ["vaultLockSleep", "vaultLockScreen"]
        let hasLegacy = old.contains { defaults.object(forKey: $0) != nil }
        defaults.set(hasLegacy ? old.contains { defaults.bool(forKey: $0) } : true, forKey: key)
        old.forEach { defaults.removeObject(forKey: $0) }
    }
    public static func enabled(defaults: UserDefaults = .standard) -> Bool { defaults.object(forKey: key) as? Bool ?? true }
    public static func expired(minutes: Int, lastInteraction: TimeInterval, now: TimeInterval) -> Bool { minutes > 0 && now - lastInteraction >= Double(minutes) * 60 }
}
