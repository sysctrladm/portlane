import Foundation

public struct UpdateVersion: Comparable, Equatable {
    private let parts: [Int]
    public init?(_ value: String) {
        let raw = value.hasPrefix("v") ? String(value.dropFirst()) : value
        let fields = raw.split(separator: ".", omittingEmptySubsequences: false)
        guard fields.count == 3 else { return nil }
        let numbers = fields.compactMap { field -> Int? in
            guard !field.isEmpty, field.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
            return Int(field)
        }
        guard numbers.count == 3 else { return nil }
        parts = numbers
    }
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.parts.lexicographicallyPrecedes(rhs.parts) }
}

public struct SoftwareRelease: Decodable, Equatable {
    public let tag_name: String
    public let body: String?
    public let draft: Bool
    public let prerelease: Bool
    public let assets: [Asset]
    public struct Asset: Decodable, Equatable {
        public let name: String
        public let state: String
        public let size: Int
    }
    public func changelogURL(installed: String) -> URL? {
        guard !draft, !prerelease, let current = UpdateVersion(installed),
              let available = UpdateVersion(tag_name), available > current else { return nil }
        let from = installed.hasPrefix("v") ? installed : "v" + installed
        return URL(string: "https://github.com/sysctrladm/portlane/compare/\(from)...\(tag_name)")
    }
    public var releaseNotesURL: URL? {
        guard !draft, !prerelease, UpdateVersion(tag_name) != nil else { return nil }
        return URL(string: "https://github.com/sysctrladm/portlane/releases/tag/\(tag_name)")
    }
    public var downloadURL: URL? {
        guard !draft, !prerelease, UpdateVersion(tag_name) != nil,
              assets.contains(where: { $0.name == "Portlane-Universal.dmg" && $0.state == "uploaded" && $0.size > 0 }) else { return nil }
        return URL(string: "https://github.com/sysctrladm/portlane/releases/download/\(tag_name)/Portlane-Universal.dmg")
    }
}

/// The latest explicit manual action takes precedence over a pending startup check.
public enum UpdateCheckOrigin: Equatable {
    case startup, settings, applicationMenu

    public func merging(_ incoming: Self) -> Self {
        incoming == .startup ? self : incoming
    }
    public func showsNotice(available: Bool, skipped: Bool) -> Bool {
        self == .startup && available && !skipped
    }
    public var showsDetails: Bool { self == .applicationMenu }
}
