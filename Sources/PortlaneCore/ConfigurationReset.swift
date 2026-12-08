import Foundation

/// Reset only application preferences, never the entire defaults domain.
public enum ConfigurationReset {
    public static let keys = [
        "sidebarVisible", "sidebarWidth", "workspaceSort", "scriptsPanelExpanded", "scriptsPanelFraction",
        "lightTheme", "accentColor", "dockIcon", "fontSize", "terminalFont", "terminalTheme",
        "customTerminalBackground", "customTerminalForeground", "customTerminalANSI",
        "terminalPaddingX", "terminalPaddingY", ScrollbackPreference.storageKey,
        "sftpLocalDirectory", "sftpMaxDownloadGiB", "sftpHidden", "serialDefaults",
        "confirmMultilinePaste", "allowAgentForwarding", "allowX11Forwarding", "allowConfiguredForwarding",
        ShortcutPreferences.storageKey, "diagnosticEnabled", "diagnosticLevel", "diagnosticRetentionDays"
    ]

    /// Back up only the resettable preferences before changing any of them.
    @discardableResult
    public static func perform(defaults: UserDefaults = .standard, directory: URL) throws -> URL {
        let values = Dictionary(uniqueKeysWithValues: keys.compactMap { key in
            defaults.object(forKey: key).map { (key, $0) }
        })
        let snapshot: [String: Any] = ["formatVersion": 1, "createdAt": Date(), "preferences": values]
        let data = try PropertyListSerialization.data(fromPropertyList: snapshot, format: .xml, options: 0)
        let backup = directory.appendingPathComponent("preferences-before-reset-\(UUID().uuidString).plist")
        try PrivateFile.write(data, to: backup)
        for key in keys { defaults.removeObject(forKey: key) }
        return backup
    }
}
