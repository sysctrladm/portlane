import Foundation

/// Unverified editor passwords are process-local and single-use. They never
/// enter a workspace export or the persistent credential vault before SSH auth.
public struct PendingHostPasswords {
    public static let lifetime: TimeInterval = 1800
    private struct Entry { let value: String; let expires: TimeInterval }
    private var entries: [String: Entry] = [:]
    public init() {}
    public static func valid(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.count <= 4096 && AuthenticationPrompt.validResponse(value)
    }
    public mutating func stage(_ value: String, for account: String, now: TimeInterval) throws {
        guard Self.valid(value) else { throw HostError.invalid("Passwords must be at most 4096 UTF-8 bytes without line breaks or NUL.") }
        purge(now: now)
        entries[account] = Entry(value: value, expires: now + Self.lifetime)
    }
    public mutating func take(for account: String, now: TimeInterval) -> String? {
        purge(now: now)
        return entries.removeValue(forKey: account)?.value
    }
    public mutating func purge(now: TimeInterval) { entries = entries.filter { $0.value.expires > now } }
    public mutating func retain(accounts: Set<String>) { entries = entries.filter { accounts.contains($0.key) } }
    public mutating func remove(_ account: String) { entries.removeValue(forKey: account) }
    public mutating func clear() { entries.removeAll() }
}
