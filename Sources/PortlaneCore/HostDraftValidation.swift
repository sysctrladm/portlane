import Foundation

/// Validation specific to the interactive host editor. Keep the less restrictive
/// Host.validate() contract for older imports and Quick Connect.
public enum HostDraftValidation {
    public static func normalized(_ draft: Host, portText: String, forTest: Bool = false) throws -> Host {
        var host = draft
        let spaces = CharacterSet.whitespacesAndNewlines
        host.name = host.name.trimmingCharacters(in: spaces)
        host.address = host.address.trimmingCharacters(in: spaces)
        host.username = host.username.trimmingCharacters(in: spaces)
        host.jumpHost = host.jumpHost.trimmingCharacters(in: spaces)
        host.folder = host.folder.split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: "/")
        // Use the visible text, not the last successful numeric TextField value.
        let port = portText.trimmingCharacters(in: spaces)
        guard !port.isEmpty, port.utf8.allSatisfy({ (48...57).contains($0) }),
              let number = Int(port), (1...65535).contains(number) else {
            throw HostError.invalid("Enter a port from 1 to 65535.")
        }
        host.port = number
        guard !host.username.isEmpty else { throw HostError.invalid("Enter an SSH username.") }
        if forTest && host.name.isEmpty { host.name = host.address }
        try host.validate()
        if host.authMode == .key && host.identityFile.trimmingCharacters(in: spaces).isEmpty {
            throw HostError.invalid("Choose an SSH private key file.")
        }
        return host
    }

    /// A password may be entered interactively later, unless the user explicitly
    /// requests that a password be saved now. An existing matching keychain
    /// credential can be retained without entering it again.
    public static func validatePasswordForSave(_ host: Host, password: String, remember: Bool, hasMatchingCredential: Bool) throws {
        if host.passwordPrompt != nil && remember && !password.isEmpty {
            guard password.utf8.count <= 4096, !password.contains("\n"), !password.contains("\r"), !password.contains("\0") else { throw HostError.invalid("Saved passwords must be at most 4096 UTF-8 bytes without line breaks or NUL.") }
        }
        if host.passwordPrompt != nil && remember && password.isEmpty && !hasMatchingCredential {
            throw HostError.invalid("Enter a password to save in Keychain, or turn off password saving.")
        }
    }
}
