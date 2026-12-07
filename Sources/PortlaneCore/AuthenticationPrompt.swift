import Foundation

/// OpenSSH askpass prompts are not all password requests. In particular, a
/// host-key question must never be answered using a stored password.
public enum AuthenticationPrompt: Equatable {
    case information, confirmation, password, passphrase, response

    public init(prompt: String, hint: String) {
        let text = prompt.lowercased()
        if hint == "none" { self = .information }
        else if hint == "confirm" || text.contains("yes/no") || text.contains("continue connecting") {
            self = .confirmation
        } else if text.contains("passphrase") { self = .passphrase }
        else if text.contains("password") { self = .password }
        else { self = .response }
    }

    public var isSecret: Bool {
        switch self {
        case .password, .passphrase, .response: return true
        case .confirmation, .information: return false
        }
    }

    /// The askpass protocol sends a single response line. Do not silently
    /// truncate a pasted multiline response or allow a NUL through it.
    public static func validResponse(_ value: String) -> Bool {
        !value.utf8.contains(where: { $0 == 10 || $0 == 13 || $0 == 0 })
    }
}
