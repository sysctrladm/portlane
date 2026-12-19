import Foundation

public enum ShortcutAction: String, CaseIterable, Codable, Identifiable {
    case quickConnect, upload, download, hiddenFiles, sidebar, localTerminal, newConnection, closeTab, splitHorizontal, splitVertical, settings, lockVault
    case nextTab, previousTab, tab1, tab2, tab3, tab4, tab5, tab6, tab7, tab8, lastTab, composer, duplicateTab
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .quickConnect: return "Quick Connect"
        case .upload: return "SFTP Upload"
        case .download: return "SFTP Download"
        case .hiddenFiles: return "SFTP Show / Hide Hidden Files"
        case .sidebar: return "Show / Hide Sidebar"
        case .localTerminal: return "New Local Terminal"
        case .newConnection: return "New Connection"
        case .closeTab: return "Close Terminal Tab"
        case .splitHorizontal: return "Split Left / Right"
        case .splitVertical: return "Split Top / Bottom"
        case .settings: return "Settings"
        case .lockVault: return "Lock Credential Vault"
        case .nextTab: return "Next Tab"
        case .previousTab: return "Previous Tab"
        case .lastTab: return "Last Tab"
        case .composer: return "Show / Hide Composer"
        case .duplicateTab: return "Duplicate Tab"
        default: return "Select Tab \(rawValue.dropFirst(3))"
        }
    }
    public var defaultBinding: ShortcutBinding {
        switch self {
        case .quickConnect: return .init(key: "k")
        case .upload: return .init(key: "u", shift: true)
        case .download: return .init(key: "j", shift: true)
        case .hiddenFiles: return .init(key: ".", shift: true)
        case .sidebar: return .init(key: "b")
        case .localTerminal: return .init(key: "t")
        case .newConnection: return .init(key: "n", shift: true)
        case .closeTab: return .init(key: "w")
        case .splitHorizontal: return .init(key: "d")
        case .splitVertical: return .init(key: "d", shift: true)
        case .settings: return .init(key: ",")
        case .lockVault: return .init(key: "l", shift: true)
        case .nextTab: return .init(key: "]", shift: true)
        case .previousTab: return .init(key: "[", shift: true)
        case .lastTab: return .init(key: "9")
        case .composer: return .init(key: "j")
        case .duplicateTab: return .init(key: "d", shift: true, option: true)
        default: return .init(key: String(rawValue.dropFirst(3)))
        }
    }
}

/// App commands always require Command. Control-only, Option-only and ordinary
/// keystrokes remain available to the terminal and never become app shortcuts.
public struct ShortcutBinding: Codable, Equatable, Hashable {
    public let key: String
    public let command: Bool
    public let shift: Bool
    public let option: Bool
    public let control: Bool
    public init(key: String, command: Bool = true, shift: Bool = false, option: Bool = false, control: Bool = false) {
        self.key = key.lowercased(); self.command = command; self.shift = shift; self.option = option; self.control = control
    }
    public static let unassigned = ShortcutBinding(key: "", command: false)
    public var isUnassigned: Bool { self == .unassigned }
    public var functionNumber: Int? {
        guard key.hasPrefix("f"), let n = Int(key.dropFirst()), (1...20).contains(n), key == "f\(n)" else { return nil }
        return n
    }
    public var display: String {
        if isUnassigned { return "Unassigned" }
        return [control ? "⌃" : "", option ? "⌥" : "", shift ? "⇧" : "", command ? "⌘" : "", key.uppercased()].filter { !$0.isEmpty }.joined(separator: " ")
    }
    public var validationError: String? {
        if isUnassigned { return nil }
        guard command else { return "Include Command to Protect Terminal Input." }
        let allowed = "abcdefghijklmnopqrstuvwxyz0123456789`-=[]\\;',./"
        guard functionNumber != nil || (key.count == 1 && allowed.contains(key)) else { return "Choose a Supported Letter, Number, Punctuation or Function Key." }
        // Preserve common system/editing shortcuts and known system combinations.
        if !option && !control && !shift && "acfhmpqvxyz`".contains(key) { return "This Shortcut Is Reserved for macOS or Editing." }
        if shift && !option && !control && ["z", "3", "4", "5", "6", "/", "?", "g", "w", "`", "a", "c", "v", "q", "s"].contains(key) { return "This Shortcut Is Reserved for macOS or Editing." }
        if option && !shift && !control && ["h", "m", "w", "d", "v", "c"].contains(key) { return "This Shortcut Is Reserved for macOS or Editing." }
        if control && !option && !shift && ["f", "q"].contains(key) { return "This Shortcut Is Reserved for macOS." }
        return nil
    }
    /// Normalizes the common shifted punctuation returned by AppKit on ANSI keyboards.
    /// Other layouts use their produced key; unsupported characters are rejected.
    public static func recorded(characters: String, command: Bool, shift: Bool, option: Bool, control: Bool) -> ShortcutBinding {
        let shifted: [String: String] = ["~":"`", "!":"1", "@":"2", "#":"3", "$":"4", "%":"5", "^":"6", "&":"7", "*":"8", "(":"9", ")":"0", "_":"-", "+":"=", "{":"[", "}":"]", "|":"\\", ":":";", "\"":"'", "<":",", ">":".", "?":"/"]
        let key: String
        if characters.unicodeScalars.count == 1, let scalar = characters.unicodeScalars.first, (0xF704...0xF717).contains(scalar.value) {
            key = "f\(scalar.value - 0xF704 + 1)"
        } else { key = shift ? (shifted[characters] ?? characters) : characters }
        // Empty input is not an explicit request to remove a shortcut.
        return .init(key: key.isEmpty ? "\u{0}" : key, command: command, shift: shift, option: option, control: control)
    }
}

public struct ShortcutPreferences: Equatable {
    public static let storageKey = "portlaneKeyboardShortcutsV1"
    private var overrides: [String: ShortcutBinding] = [:]
    public init() {}
    public init(stored: String) {
        guard let values = try? JSONDecoder().decode([String: ShortcutBinding].self, from: Data(stored.utf8)) else { return }
        // All-or-nothing validation prevents corrupt preferences from installing
        // duplicates, forbidden combinations or silently swallowing terminal keys.
        var candidate = Self()
        for action in ShortcutAction.allCases {
            if let value = values[action.rawValue] {
                guard value.validationError == nil else { return }
                candidate.overrides[action.rawValue] = value
            }
        }
        // Older preferences may already use the new action's default. Preserve
        // all existing custom shortcuts, leaving only the new action unassigned.
        if values[ShortcutAction.hiddenFiles.rawValue] == nil,
           candidate.conflict(for: ShortcutAction.hiddenFiles.defaultBinding, excluding: .hiddenFiles) != nil {
            candidate.overrides[ShortcutAction.hiddenFiles.rawValue] = .unassigned
        }
        if values[ShortcutAction.lockVault.rawValue] == nil,
           candidate.conflict(for: ShortcutAction.lockVault.defaultBinding, excluding: .lockVault) != nil {
            candidate.overrides[ShortcutAction.lockVault.rawValue] = .unassigned
        }
        for action in ShortcutAction.allCases where values[action.rawValue] == nil && candidate.conflict(for: action.defaultBinding, excluding: action) != nil {
            if [.nextTab, .previousTab, .tab1, .tab2, .tab3, .tab4, .tab5, .tab6, .tab7, .tab8, .lastTab, .composer, .duplicateTab].contains(action) { candidate.overrides[action.rawValue] = .unassigned }
        }
        let assigned = ShortcutAction.allCases.map { candidate.binding(for: $0) }.filter { !$0.isUnassigned }
        guard Set(assigned).count == assigned.count else { return }
        self = candidate
    }
    public var stored: String {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(overrides)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }
    public func binding(for action: ShortcutAction) -> ShortcutBinding { overrides[action.rawValue] ?? action.defaultBinding }
    public func isCustomized(_ action: ShortcutAction) -> Bool { binding(for: action) != action.defaultBinding }
    public var customizedCount: Int { ShortcutAction.allCases.filter { isCustomized($0) }.count }
    public func conflict(for value: ShortcutBinding, excluding action: ShortcutAction) -> ShortcutAction? {
        guard !value.isUnassigned else { return nil }
        return ShortcutAction.allCases.first { $0 != action && binding(for: $0) == value }
    }
    @discardableResult public mutating func assign(_ value: ShortcutBinding, to action: ShortcutAction, reassign: Bool = false) -> Bool {
        guard value.validationError == nil else { return false }
        if let other = conflict(for: value, excluding: action) {
            guard reassign else { return false }
            overrides[other.rawValue] = .unassigned
        }
        if value == action.defaultBinding { overrides.removeValue(forKey: action.rawValue) }
        else { overrides[action.rawValue] = value }
        return true
    }
    @discardableResult public mutating func restore(_ action: ShortcutAction, reassign: Bool = false) -> Bool {
        assign(action.defaultBinding, to: action, reassign: reassign)
    }
    public mutating func restoreAll() { overrides.removeAll() }
}
