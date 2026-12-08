import Foundation

/// A synchronous AppKit modal can dispatch other queued main-thread actions.
/// Reject overlapping requests instead of opening a second modal or silently
/// treating a pending decision as permission to connect without the vault.
public struct VaultUnlockGate {
    public private(set) var isActive = false
    public init() {}
    public mutating func begin() throws {
        guard !isActive else { throw VaultUnlockError.alreadyInProgress }
        isActive = true
    }
    public mutating func end() { isActive = false }
}

public enum VaultUnlockError: LocalizedError, Equatable {
    case cancelled, alreadyInProgress
    public var errorDescription: String? {
        switch self {
        case .cancelled: return "Vault unlock cancelled. Connection not started."
        case .alreadyInProgress: return "A vault unlock is already in progress. Retry this connection after it finishes."
        }
    }
}

public enum VaultConnectionUnlock {
    /// Cancelling creation retains the existing connect-without-saving option.
    /// Cancelling an existing vault unlock must never fall through to askpass.
    public static func mayUseVault(existed: Bool, accepted: Bool) throws -> Bool {
        if accepted { return true }
        if existed { throw VaultUnlockError.cancelled }
        return false
    }
}
