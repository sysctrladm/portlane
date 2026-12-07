import Foundation

public enum FolderDeletionMode: String, CaseIterable {
    case deleteContents, keepHosts
}

/// A pure snapshot of the affected subtree. Paths are matched at component boundaries,
/// not by a bare string prefix (e.g. Production never matches Production-Backup).
public struct FolderDeletionPlan {
    public let path: String
    public let mode: FolderDeletionMode
    public let parent: String
    public let containedHosts: [Host]
    public let subfolderCount: Int
    public let workspace: Workspace

    public var removedHosts: [Host] { mode == .deleteContents ? containedHosts : [] }
    public var removedHostIDs: Set<UUID> { Set(removedHosts.map(\.id)) }
    public var credentialHosts: [Host] {
        let retained = Set(workspace.hosts.filter { $0.serial == nil }.map(\.credentialAccount))
        var seen = Set<String>()
        return removedHosts.filter { $0.serial == nil && !retained.contains($0.credentialAccount) && seen.insert($0.credentialAccount).inserted }
    }

    public init(path: String, mode: FolderDeletionMode, from original: Workspace) throws {
        _ = try original.validated()
        let paths = FolderPaths.all(original.folders + original.hosts.map(\.folder))
        guard !path.isEmpty, paths.contains(path) else { throw HostError.invalid("That folder no longer exists.") }
        self.path = path; self.mode = mode
        let parent = path.split(separator: "/").dropLast().joined(separator: "/")
        self.parent = parent
        func contains(_ candidate: String) -> Bool { candidate == path || candidate.hasPrefix(path + "/") }
        containedHosts = original.hosts.filter { contains($0.folder) }
        subfolderCount = paths.filter { $0 != path && contains($0) }.count
        var updated = original
        updated.folders.removeAll(where: contains)
        if mode == .deleteContents {
            updated.hosts.removeAll { contains($0.folder) }
        } else {
            for index in updated.hosts.indices where contains(updated.hosts[index].folder) {
                updated.hosts[index].folder = parent
            }
        }
        // Preserve an implicit parent even if the removed subtree was its only child.
        if !parent.isEmpty && !FolderPaths.all(updated.folders + updated.hosts.map(\.folder)).contains(parent) {
            updated.folders.append(parent)
        }
        workspace = try updated.validated()
    }

    /// Commit before any irreversible side effect. Attempt every credential cleanup even
    /// if one fails, and report failures without pretending the workspace was rolled back.
    @discardableResult
    public func apply(deleteCredentials: Bool = true, persist: (Workspace) throws -> Void,
                      disconnect: (Set<UUID>) -> Void,
                      removeCredential: (Host) throws -> Void) throws -> [Error] {
        try persist(workspace)
        if !removedHostIDs.isEmpty { disconnect(removedHostIDs) }
        var errors: [Error] = []
        for host in deleteCredentials ? credentialHosts : [] {
            do { try removeCredential(host) } catch { errors.append(error) }
        }
        return errors
    }
}
