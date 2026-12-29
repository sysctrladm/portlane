import Foundation

public enum VaultLockPolicy: String, CaseIterable {
    case oneMinute, fiveMinutes, fifteenMinutes, thirtyMinutes, oneHour, screenLock, appRestart

    public var minutes: Int? {
        switch self {
        case .oneMinute: return 1
        case .fiveMinutes: return 5
        case .fifteenMinutes: return 15
        case .thirtyMinutes: return 30
        case .oneHour: return 60
        case .screenLock, .appRestart: return nil
        }
    }
    public var title: String {
        switch self {
        case .oneMinute: return "After 1 Minute"
        case .fiveMinutes: return "After 5 Minutes"
        case .fifteenMinutes: return "After 15 Minutes"
        case .thirtyMinutes: return "After 30 Minutes"
        case .oneHour: return "After 1 Hour"
        case .screenLock: return "On Screen Lock"
        case .appRestart: return "On App Restart"
        }
    }
}

public enum VaultAutoLockPreference {
    public static let policyKey = "vaultAutomaticLockPolicy"
    public static let key = "vaultLockMac"
    public static let masterKey = "vaultAutoLockEnabled"

    public static func policy(defaults: UserDefaults = .standard) -> VaultLockPolicy {
        if let raw = defaults.string(forKey: policyKey) {
            return VaultLockPolicy(rawValue: raw) ?? .appRestart
        }
        // Preserve active legacy choices. When both triggers were enabled,
        // retain the timed policy; the new policies are mutually exclusive.
        let minutes = defaults.integer(forKey: "vaultLockMinutes")
        let legacyKeys = ["vaultLockSleep", "vaultLockScreen"]
        let explicitMac = defaults.object(forKey: key) as? Bool
        let legacyMac = legacyKeys.contains { defaults.bool(forKey: $0) }
        let active = defaults.object(forKey: masterKey) as? Bool ?? (minutes > 0 || explicitMac == true || legacyMac)
        guard active else { return .appRestart }
        if minutes > 0 {
            return VaultLockPolicy.allCases.last { $0.minutes.map { $0 <= minutes } ?? false } ?? .oneMinute
        }
        return (explicitMac ?? (legacyKeys.contains { defaults.object(forKey: $0) != nil } ? legacyMac : true)) ? .screenLock : .appRestart
    }
    public static func migrate(defaults: UserDefaults = .standard, existingVault: Bool = false) {
        defaults.set(policy(defaults: defaults).rawValue, forKey: policyKey)
        for old in [key, masterKey, "vaultLockMinutes", "vaultLockSleep", "vaultLockScreen"] {
            defaults.removeObject(forKey: old)
        }
    }
    public static func autoLockEnabled(defaults: UserDefaults = .standard) -> Bool { policy(defaults: defaults) != .appRestart }
    public static func enabled(defaults: UserDefaults = .standard) -> Bool { shouldLockWithMac(defaults: defaults) }
    public static func shouldLockWithMac(defaults: UserDefaults = .standard) -> Bool { policy(defaults: defaults) == .screenLock }
    public static func shouldLockForInactivity(defaults: UserDefaults = .standard, lastInteraction: TimeInterval, now: TimeInterval) -> Bool {
        expired(minutes: policy(defaults: defaults).minutes ?? 0, lastInteraction: lastInteraction, now: now)
    }
    public static func expired(minutes: Int, lastInteraction: TimeInterval, now: TimeInterval) -> Bool { minutes > 0 && now - lastInteraction >= Double(minutes) * 60 }
}
