import Foundation

/// Migrate only when the current service is missing. A failed migration leaves the
/// legacy value available; a failed current-service lookup is never treated as missing.
public enum CredentialMigration {
    public static func read(current: () throws -> String?, legacy: () throws -> String?,
                            create: (String) throws -> Void, removeLegacy: () throws -> Void,
                            migrationFailed: (Error) -> Void) throws -> String? {
        if let value = try current() { return value }
        guard let value = try legacy() else { return nil }
        do {
            try create(value)
            guard try current() == value else { throw HostError.invalid("Credential migration verification failed.") }
            try removeLegacy()
        } catch { migrationFailed(error) }
        return value
    }
}
