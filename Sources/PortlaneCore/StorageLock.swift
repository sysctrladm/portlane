import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Held for the lifetime of a writable workspace; never truncate or unlink the lock.
public final class StorageLock {
    private let fd: Int32
    public init(directory: URL, name: String = ".workspace.lock") throws {
        var info = stat()
        guard lstat(directory.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFDIR,
              info.st_uid == getuid() else { throw HostError.invalid("Unsafe workspace directory.") }
        let descriptor = open(directory.appendingPathComponent(name).path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw HostError.invalid("Could not open the workspace lock.") }
        guard fstat(descriptor, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
              info.st_uid == getuid(), flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            close(descriptor); throw HostError.invalid("Another Portlane instance is using this workspace. Close it before editing.")
        }
        fd = descriptor
    }
    deinit { close(fd) }
}

/// Backup is prepared before the authoritative active-file rename. No fallible
/// secondary writes are performed after the commit point. A crash before commit
/// may leave a newer recovery copy; the active file always remains authoritative.
public enum VaultCommit {
    public static func write(active: URL, backup: URL, next: Data, recovery: Data, rollback: Data? = nil,
                             writer: (Data, URL) throws -> Void = PrivateFile.write) throws {
        try writer(recovery, backup)
        do {try writer(next, active)} catch {
            // Best effort recovery of the old backup after an ordinary write
            // failure. The active file has not committed. Power loss can still
            // leave a newer recovery copy, which is never opened automatically.
            if let rollback {try? writer(rollback,backup)}
            throw error
        }
    }
    public static func authorizeRestore<T>(existing: Bool, verifyCurrent: () throws -> Void,
                                        verifyBackup: () throws -> T) throws -> T {
        if existing { try verifyCurrent() }
        return try verifyBackup()
    }
}

/// Preserve explicitly retained deleted-host credentials; remove old identities
/// only for UUIDs that still exist in the workspace with a different policy.
public enum CredentialLifecycle {
    public static func retain(account:String,live:[UUID:String])->Bool {
        guard let split=account.firstIndex(of:"|"),let id=UUID(uuidString:String(account[..<split])),let expected=live[id] else{return true}
        return account==expected
    }
}
