import Foundation

/// The bounded history preference is captured when a terminal is created.
/// Values above the new maximum are clamped, and unsupported lower values
/// use the default. Existing terminal buffers are never resized here.
public enum ScrollbackPreference {
    public static let storageKey = "terminalScrollbackLines"
    public static let defaultLines = 5_000
    public static let maximumLines = 10_000
    public static let choices = [500, 1_000, 2_500, 5_000, 10_000]

    public static func normalized(_ value: Int?) -> Int {
        guard let value else { return defaultLines }
        if value > maximumLines { return maximumLines }
        return choices.contains(value) ? value : defaultLines
    }

    public static func read(from defaults: UserDefaults = .standard) -> Int {
        let raw = defaults.object(forKey: storageKey)
        let stored = (raw as? Int) ?? (raw as? Int64).flatMap { Int(exactly: $0) }
        let result = normalized(stored)
        // Persist the migration of older 25,000 / 50,000-line preferences.
        if let stored, stored != result { defaults.set(result, forKey: storageKey) }
        return result
    }
}
