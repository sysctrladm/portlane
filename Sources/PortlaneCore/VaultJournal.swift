import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Active is always authoritative. The journal contains no credentials or keys.
/// All calls must be serialized under the existing vault process lock.
public enum VaultJournal {
    public static let markerName = ".vault-commit-pending"
    private static let markerData = Data("Portlane vault commit v1\n".utf8)
    private static func exists(_ url: URL) throws -> Bool {
        var st = stat()
        if lstat(url.path, &st) != 0 {
            if errno == ENOENT { return false }
            throw HostError.invalid("Cannot inspect vault transaction state.")
        }
        guard (st.st_mode & S_IFMT) == S_IFREG, st.st_uid == getuid() else {
            throw HostError.invalid("Unsafe vault transaction file.")
        }
        return true
    }
    private static func clear(_ url: URL) throws {
        if unlink(url.path) != 0 && errno != ENOENT {
            throw HostError.invalid("Cannot clear vault transaction marker.")
        }
    }
    public static func recover(active: URL, backup: URL, marker: URL,
                               recovery: (URL) throws -> Data,
                               writer: (Data, URL) throws -> Void = PrivateFile.write) throws {
        guard try exists(marker) else { return }
        // Marker contents are not trusted input or interpreted as a path.
        // A missing active file after an interrupted initial creation is safe
        // only if no backup exists. Never resurrect a vault automatically.
        if try exists(active) { try writer(recovery(active), backup) }
        else if try exists(backup) { throw HostError.invalid("Active vault missing during recovery. Restore an exported backup manually.") }
        try clear(marker)
    }
    /// Returns false if the active write committed but the recovery copy or
    /// marker cleanup needs retry. Never report an already committed write as failed.
    public static func commit(active: URL, backup: URL, marker: URL, next: Data,
                              recovery: Data,
                              writer: (Data, URL) throws -> Void = PrivateFile.write) throws -> Bool {
        guard try !exists(marker) else { throw HostError.invalid("Recover the pending vault transaction first.") }
        try writer(markerData, marker)
        // If this throws, leave the marker for recovery from the old active file.
        try writer(next, active)
        do { try writer(recovery, backup); try clear(marker); return true }
        catch { return false }
    }
}
