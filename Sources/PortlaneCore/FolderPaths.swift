import Foundation

/// Folder paths use the same slash-separated representation as saved hosts.
public enum FolderPaths {
    public static func all(_ paths: [String]) -> [String] {
        var result = Set<String>()
        for path in paths {
            let parts = path.split(separator: "/")
            guard !parts.isEmpty else { continue }
            for count in 1...parts.count {
                result.insert(parts.prefix(count).joined(separator: "/"))
            }
        }
        return result.sorted { lhs, rhs in
            let order = lhs.localizedStandardCompare(rhs)
            return order == .orderedSame ? lhs < rhs : order == .orderedAscending
        }
    }

    public static func normalizeNew(_ raw: String) throws -> String {
        guard !raw.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            throw HostError.invalid("Folder names cannot contain control characters.")
        }
        let parts = raw.split(separator: "/", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !parts.isEmpty, parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else {
            throw HostError.invalid("Enter a folder name or nested path such as Production/Servers.")
        }
        return parts.joined(separator: "/")
    }

    public static func adding(_ raw: String, to workspace: Workspace) throws -> Workspace {
        let path = try normalizeNew(raw)
        let existing = all(workspace.folders + workspace.hosts.map(\.folder))
        guard !existing.contains(path) else { throw HostError.invalid("That folder already exists.") }
        var updated = workspace
        updated.folders.append(path)
        return try updated.validated()
    }
    public static func renamedPath(_ path: String, from old: String, to new: String) -> String {
        if path == old { return new }
        if path.hasPrefix(old + "/") { return new + path.dropFirst(old.count) }
        return path
    }

    public static func renaming(_ old: String, to rawName: String, in workspace: Workspace) throws -> Workspace {
        let existing = all(workspace.folders + workspace.hosts.map(\.folder))
        guard existing.contains(old) else { throw HostError.invalid("Folder no longer exists.") }
        let name = try normalizeNew(rawName)
        guard !name.contains("/") else { throw HostError.invalid("Enter a single folder name.") }
        let new = (old.split(separator: "/").dropLast().map(String.init) + [name]).joined(separator: "/")
        if old == new { return workspace }
        guard !existing.contains(new) else { throw HostError.invalid("That folder already exists.") }
        var updated = workspace
        updated.folders = workspace.folders.map { renamedPath($0, from: old, to: new) }
        for index in updated.hosts.indices {
            updated.hosts[index].folder = renamedPath(updated.hosts[index].folder, from: old, to: new)
        }
        return try updated.validated()
    }
}
