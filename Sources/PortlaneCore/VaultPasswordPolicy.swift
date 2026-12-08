import Foundation

/// Keep form validation and encryption policy identical. Compare the actual
/// UTF-8 bytes: Swift String equality alone permits canonical equivalents.
public enum VaultPasswordPolicy {
    public static func validationError(_ password: String) -> String? {
        if password.count < 12 { return "Master Password must contain at least 12 characters." }
        if password.utf8.count > 4096 { return "Master Password must not exceed 4096 UTF-8 bytes." }
        if password.contains("\0") { return "Master Password must not contain null characters." }
        return nil
    }
    public static func confirmationError(_ password: String, _ confirmation: String) -> String? {
        if let error = validationError(password) { return error }
        if !password.utf8.elementsEqual(confirmation.utf8) { return "Master Passwords do not match." }
        return nil
    }
}
