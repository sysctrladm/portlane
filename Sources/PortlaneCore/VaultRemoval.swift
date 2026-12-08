import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Called only after authenticating the current vault and taking its process
/// lock. Remove known local backups first, leaving the active vault intact if
/// any backup removal fails. Never follow symlinks or traverse directories.
public enum VaultRemoval {
    public static func removeFiles(in directory: URL, authorize: () throws -> Void) throws {
        try authorize()
        let names = [DeferredCredentialCleanup.name, VaultJournal.markerName, "credentials.previous.vault", "credentials.before-restore.vault", "credentials.vault"]
        for (index, name) in names.enumerated() {
            let path = directory.appendingPathComponent(name).path
            if unlink(path) != 0 {
                let code = errno
                if code == ENOENT && index < names.count - 1 { continue }
                throw HostError.invalid("Could not remove \(name). The active vault was not removed; some local backups may already have been removed. (Error \(code))")
            }
        }
    }
}
