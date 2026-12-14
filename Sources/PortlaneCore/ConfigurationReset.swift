import Foundation
import CoreFoundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Reset and restore only application preferences, never the entire defaults domain.
public enum ConfigurationReset {
    public static let keys = [
        "sidebarVisible", "sidebarWidth", "workspaceSort", "scriptsPanelExpanded", "scriptsPanelFraction", "composerHeight",
        "lightTheme", "accentColor", "fontSize", "terminalFont", "terminalTheme",
        "customTerminalBackground", "customTerminalForeground", "customTerminalANSI",
        "terminalPaddingX", "terminalPaddingY", ScrollbackPreference.storageKey,
        "sftpLocalDirectory", "sftpMaxDownloadGiB", SFTPTransferDisplay.storageKey, "sftpHidden", "serialDefaults",
        ConfirmationPreferences.quitKey, ConfirmationPreferences.closeKey, "confirmMultilinePaste", "allowAgentForwarding", "allowX11Forwarding", "allowConfiguredForwarding",
        ShortcutPreferences.storageKey, "diagnosticEnabled", "diagnosticLevel", "diagnosticRetentionDays", DiagnosticPreferences.performanceKey, DiagnosticPreferences.terminationKey
    ]

    /// Back up only the resettable preferences before changing any of them.
    @discardableResult
    public static func perform(defaults: UserDefaults = .standard, directory: URL) throws -> URL {
        let backup = try saveBackup(defaults: defaults, directory: directory, reason: "reset")
        for key in keys { defaults.removeObject(forKey: key) }
        IconPreference.removeLegacySelection(defaults: defaults)
        return backup
    }
    private static func saveBackup(defaults: UserDefaults, directory: URL, reason: String) throws -> URL {
        let values = Dictionary(uniqueKeysWithValues: keys.compactMap { key in
            defaults.object(forKey: key).map { (key, $0) }
        })
        let snapshot: [String: Any] = ["formatVersion": 1, "createdAt": Date(), "preferences": values]
        let data = try PropertyListSerialization.data(fromPropertyList: snapshot, format: .xml, options: 0)
        let backup = directory.appendingPathComponent("preferences-before-\(reason)-\(UUID().uuidString).plist")
        guard data.count <= maximumBytes else { throw HostError.invalid("Configuration Backup Exceeds 1 MiB.") }
        try PrivateFile.write(data, to: backup)
        return backup
    }

    public static let maximumBytes = 1_048_576
    public static let sortOptions = ["Name (A–Z)", "Name (Z–A)", "Date added (newest)", "Date added (oldest)", "Recently opened", "Manual"]
    public static func sortTitle(_ value: String) -> String {
        value.replacingOccurrences(of: "Date added", with: "Date Added").replacingOccurrences(of: "Recently opened", with: "Recently Opened").replacingOccurrences(of: "(newest)", with: "(Newest)").replacingOccurrences(of: "(oldest)", with: "(Oldest)")
    }
    public struct Snapshot {
        fileprivate let values: [String: Any]
        public let createdAt: Date
        public var count: Int { values.count }
        public var disablesPasteConfirmation: Bool { values["confirmMultilinePaste"] as? Bool == false }
        public var enablesForwarding: Bool {
            ["allowAgentForwarding", "allowX11Forwarding", "allowConfiguredForwarding"].contains { values[$0] as? Bool == true }
        }
    }
    public static func read(_ url: URL) throws -> Snapshot {
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? file.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
              info.st_size >= 0, info.st_size <= maximumBytes else { throw HostError.invalid("Choose a Regular Configuration Backup File of at Most 1 MiB.") }
        var data = Data()
        while data.count <= maximumBytes {
            guard let chunk = try file.read(upToCount: min(65536, maximumBytes + 1 - data.count)), !chunk.isEmpty else { break }
            data.append(chunk)
        }
        return try decode(data)
    }
    public static func decode(_ data: Data) throws -> Snapshot {
        guard data.count <= maximumBytes,
              let root = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              Set(root.keys) == Set(["formatVersion", "createdAt", "preferences"]), number(root["formatVersion"]) == 1,
              let date = root["createdAt"] as? Date, date.timeIntervalSinceReferenceDate.isFinite,
              let values = root["preferences"] as? [String: Any] else { throw HostError.invalid("Unsupported Configuration Backup.") }
        var checked: [String: Any] = [:]
        for (key, value) in values {
            if key == IconPreference.legacyStorageKey {
                // Accept old icon names without restoring an obsolete preference.
                guard let name = value as? String, name.utf8.count <= 65536,
                      !name.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
                    throw HostError.invalid("Invalid Backup Preference: \(key)")
                }
                continue
            }
            guard keys.contains(key) else { throw HostError.invalid("Unsupported Preference: \(key)") }
            checked[key] = try validate(key, value)
        }
        return Snapshot(values: checked, createdAt: date)
    }
    @discardableResult
    public static func restore(_ snapshot: Snapshot, defaults: UserDefaults = .standard, directory: URL) throws -> URL {
        let backup = try saveBackup(defaults: defaults, directory: directory, reason: "restore")
        for key in keys {
            if let value = snapshot.values[key] { defaults.set(value, forKey: key) }
            else { defaults.removeObject(forKey: key) }
        }
        IconPreference.removeLegacySelection(defaults: defaults)
        return backup
    }
    /// Read-only validation; never returns preference values or their names.
    public static func invalidPreferenceCount(defaults: UserDefaults = .standard) -> Int {
        keys.reduce(0) { count,key in
            guard let value=defaults.object(forKey:key) else {return count}
            return count + ((try? validate(key,value)) == nil ? 1 : 0)
        }
    }
    public static func shortcutsValid(defaults: UserDefaults = .standard) -> Bool {
        guard let value=defaults.object(forKey:ShortcutPreferences.storageKey) else {return true}
        return (try? validate(ShortcutPreferences.storageKey,value)) != nil
    }
    private static func number(_ value: Any?) -> Double? {
        guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue.isFinite else { return nil }
        return n.doubleValue
    }
    private static func validate(_ key: String, _ value: Any) throws -> Any {
        let invalid = HostError.invalid("Invalid Backup Preference: \(key)")
        func text() throws -> String {
            guard let s = value as? String, s.utf8.count <= 65536, !s.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { throw invalid }; return s
        }
        func bounded(_ range: ClosedRange<Double>) throws -> Double {
            guard let n = number(value), range.contains(n) else { throw invalid }; return n
        }
        func choice(_ choices: [Int]) throws -> Int {
            guard let n = number(value), let i = Int(exactly: n), choices.contains(i) else { throw invalid }; return i
        }
        func stringChoice(_ choices: [String]) throws -> String {
            let s = try text(); guard choices.contains(s) else { throw invalid }; return s
        }
        switch key {
        case "sidebarVisible", "scriptsPanelExpanded", "lightTheme", "sftpHidden", ConfirmationPreferences.quitKey, ConfirmationPreferences.closeKey, "confirmMultilinePaste", "allowAgentForwarding", "allowX11Forwarding", "allowConfiguredForwarding", "diagnosticEnabled", DiagnosticPreferences.performanceKey, DiagnosticPreferences.terminationKey:
            guard let n = value as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() else { throw invalid }; return n.boolValue
        case "sidebarWidth": return try bounded(175...420)
        case "composerHeight": return try bounded(85...300)
        case "scriptsPanelFraction": return try bounded(ScriptsPanelLayout.minimumFraction...ScriptsPanelLayout.maximumFraction)
        case "fontSize": return try bounded(10...24)
        case "terminalPaddingX", "terminalPaddingY": return try bounded(0...24)
        case "workspaceSort": return try stringChoice(sortOptions)
        case "accentColor": return try stringChoice(["54DFBB", "34C759", "64A8F5", "B4A0E5", "E5B567", "C0C0C0"])
        case "terminalTheme": return try stringChoice(["Follow Interface", "Custom"] + TerminalPalette.all.map(\.name))
        case "terminalFont", "customTerminalBackground", "customTerminalForeground", "customTerminalANSI": return try text()
        case "sftpLocalDirectory": return try text()
        case SFTPTransferDisplay.storageKey: return try stringChoice(SFTPTransferDisplay.allCases.map(\.rawValue))
        case ScrollbackPreference.storageKey: return ScrollbackPreference.normalized(try choice(ScrollbackPreference.choices + [25_000, 50_000]))
        case "sftpMaxDownloadGiB": return try choice([1, 10, 50, 100, 500, 1024])
        case "diagnosticLevel": return try choice(LogLevel.allCases.map(\.rawValue))
        case "diagnosticRetentionDays": return try choice(DiagnosticRetention.choices)
        case "serialDefaults":
            guard let d = value as? Data, d.count <= 16384, var profile = try? JSONDecoder().decode(SerialProfile.self, from: d) else { throw invalid }
            profile.device = "/dev/cu.defaults"; guard (try? profile.validate()) != nil else { throw invalid }
            profile.device = ""; return try JSONEncoder().encode(profile)
        case ShortcutPreferences.storageKey:
            let s = try text()
            guard let decoded = try? JSONDecoder().decode([String: ShortcutBinding].self, from: Data(s.utf8)), decoded.allSatisfy({ ShortcutAction(rawValue: $0.key) != nil && $0.value.validationError == nil }) else { throw invalid }
            let preferences = ShortcutPreferences(stored: s)
            guard decoded.allSatisfy({ key, binding in ShortcutAction(rawValue: key).map { preferences.binding(for: $0) == binding } ?? false }) else { throw invalid }
            return preferences.stored
        default: throw invalid
        }
    }
}
