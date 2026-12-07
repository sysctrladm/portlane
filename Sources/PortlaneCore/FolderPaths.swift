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
}
