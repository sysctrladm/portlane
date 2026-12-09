import Foundation

/// Selection is local UI state, independent of file I/O and gesture timing.
public struct SFTPRowSelection {
    public enum Click { case primary, contextual }
    public private(set) var anchor: String?
    private var lastPrimaryID: String?
    public init() {}

    public mutating func select(_ id: String, visibleIDs: [String], current: Set<String>,
                                click: Click, command: Bool = false, shift: Bool = false,
                                repeated: Bool = false) -> Set<String> {
        guard let b = visibleIDs.firstIndex(of: id) else { return current }
        if click == .contextual {
            lastPrimaryID = nil
            if current.contains(id) { return current }
            anchor = id
            return [id]
        }
        // The second mouse-down of a double-click must not toggle a row twice.
        if repeated && lastPrimaryID == id { return current }
        lastPrimaryID = id
        if shift {
            let start = anchor.flatMap { current.contains($0) ? $0 : nil }
                ?? (current.count == 1 ? current.first : nil) ?? id
            let a = visibleIDs.firstIndex(of: start) ?? b
            anchor = visibleIDs[a]
            let range = Set(visibleIDs[min(a, b)...max(a, b)])
            return command ? current.union(range) : range
        }
        anchor = id
        if command {
            var next = current
            if !next.insert(id).inserted { next.remove(id) }
            return next
        }
        return [id]
    }
}
