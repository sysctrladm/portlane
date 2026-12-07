import Foundation

/// Persisted display names from older releases are migrated without changing the
/// preference key or any other workspace settings.
public enum IconPreference: String, CaseIterable {
    case graphite = "Graphite"
    case titanium = "Titanium"
    case keystone = "Keystone"
    case onyx = "Onyx"

    public static let defaultIcon: Self = .keystone

    public var resourceName: String {
        switch self {
        case .graphite: return "GraphitePro"
        case .titanium: return "SilverMint"
        case .keystone: return "AppIcon"
        case .onyx: return "Onyx"
        }
    }

    public static func resolve(_ stored: String?) -> Self {
        switch stored {
        case "Graphite", "Graphite Pro": return .graphite
        case "Titanium", "Silver Mint", "Silver & Mint": return .titanium
        case "Keystone", "Command Key": return .keystone
        case "Onyx": return .onyx
        // Removed icons and unknown values use the default.
        default: return defaultIcon
        }
    }
}
