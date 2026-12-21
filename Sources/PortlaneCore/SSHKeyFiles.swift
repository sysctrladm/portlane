import Foundation

/// Local references only; never reads or stores private key contents.
public enum SSHKeyFiles {
    public static let defaultKey = "sshDefaultKeyFile"
    public static let listKey = "sshLocalKeyFiles"
    public static func validateReadable(_ path: String) throws {
        let expanded = (path as NSString).expandingTildeInPath
        guard expanded.hasPrefix("/"), !path.contains("%"), path.utf8.count <= 4096,
              !path.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            throw HostError.invalid("Choose a valid SSH private key file.")
        }
        var directory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: expanded, isDirectory: &directory), !directory.boolValue,
              FileManager.default.isReadableFile(atPath: expanded) else {
            throw HostError.invalid("SSH private key file is missing or unreadable.")
        }
    }
    public static func configuredDefault(_ defaults: UserDefaults = .standard) -> String {
        defaults.string(forKey: defaultKey) ?? ""
    }
    public static func paths(_ defaults: UserDefaults = .standard) -> [String] {
        defaults.stringArray(forKey: listKey) ?? []
    }
    public static func validateSelection(_ host: Host, defaultKeyFile: String) throws {
        if host.authMode == .defaultKey { try validateReadable(defaultKeyFile) }
        if host.authMode == .key { try validateReadable(host.identityFile) }
    }
}
