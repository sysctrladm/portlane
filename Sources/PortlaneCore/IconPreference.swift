import Foundation

/// Compatibility only: Onyx is now the sole bundled application icon.
public enum IconPreference {
    public static let legacyStorageKey = "dockIcon"
    public static func removeLegacySelection(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: legacyStorageKey)
    }
}
