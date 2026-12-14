import Foundation

public enum TabNavigation {
    public static func index(count: Int, selected: Int?, number: Int) -> Int? {
        guard count > 0, (1...9).contains(number) else { return nil }
        let index = number == 9 ? count - 1 : number - 1
        return index < count ? index : nil
    }
    public static func adjacent(count: Int, selected: Int?, forward: Bool) -> Int? {
        guard count > 0 else { return nil }
        guard let selected, (0..<count).contains(selected) else { return forward ? 0 : count - 1 }
        return (selected + (forward ? 1 : count - 1)) % count
    }
}

public enum ComposerPolicy {
    public static let maximumBytes = 256 * 1024
    // Reject control sequences, including C1 and Unicode formatting controls.
    // Raw terminal writes must not turn a tab into shell completion or an ESC
    // into an interactive editor command. Newlines are handled explicitly.
    public static func hasUnsafeControls(_ text: String, allowTab: Bool = false) -> Bool {
        text.unicodeScalars.contains { scalar in
            if scalar.value == 10 || scalar.value == 13 || (allowTab && scalar.value == 9) { return false }
            return CharacterSet.controlCharacters.contains(scalar) || (0x80...0x9f).contains(scalar.value)
        }
    }
    public static func payload(_ text: String, execute: Bool) -> String? {
        guard text.utf8.count <= maximumBytes, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !hasUnsafeControls(text) else { return nil }
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        if !execute { return normalized.contains("\n") ? nil : normalized }
        let payload = normalized.replacingOccurrences(of: "\n", with: "\r")
        return payload.hasSuffix("\r") ? payload : payload + "\r"
    }
}
