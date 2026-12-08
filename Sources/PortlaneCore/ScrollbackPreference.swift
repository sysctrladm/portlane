import Foundation

/// The bounded history preference is captured when a terminal is created.
/// Invalid or obsolete stored values never allocate an unbounded history buffer.
public enum ScrollbackPreference {
    public static let storageKey = "terminalScrollbackLines"
    public static let defaultLines = 10_000
    public static let choices = [1_000, 5_000, 10_000, 25_000, 50_000]

    public static func normalized(_ value: Int?) -> Int {
        guard let value, choices.contains(value) else { return defaultLines }
        return value
    }

    public static func read(from defaults: UserDefaults = .standard) -> Int {
        normalized(defaults.object(forKey: storageKey) as? Int)
    }
}
