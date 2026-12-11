import Foundation

/// Bind the user's confirmation to the original target rather than current selection.
public struct WorkspaceCloseRequest: Equatable, Identifiable {
    public enum Target: Equatable {
        case tab(sessionID: UUID, title: String)
        case pane(sessionIDs: [UUID])
    }
    public let id: UUID
    public let paneID: UUID
    public let target: Target

    public init(paneID: UUID, target: Target, id: UUID = UUID()) {
        self.id = id
        self.paneID = paneID
        self.target = target
    }

    public var title: String {
        switch target {
        case .tab: return "Close Tab"
        case .pane: return "Close Pane"
        }
    }
    public var confirmTitle: String {
        switch target {
        case .tab: return "Close Tab"
        case .pane: return "Close Pane"
        }
    }
    public var message: String {
        switch target {
        case let .tab(_, title):
            return "Close “\(title)”? Its session will end. Running commands or file transfers may be interrupted."
        case let .pane(ids):
            return ids.isEmpty ? "Close this empty pane?" : "Close this pane and its \(ids.count) \(ids.count == 1 ? "tab" : "tabs")? Running commands or file transfers may be interrupted."
        }
    }
    /// A pane confirmation cannot close a tab added after the request was made.
    public func matches(paneID: UUID, sessionIDs: [UUID]) -> Bool {
        guard self.paneID == paneID else { return false }
        switch target {
        case let .tab(id, _): return sessionIDs.contains(id)
        case let .pane(ids): return Set(ids) == Set(sessionIDs)
        }
    }

    public static func shouldRemoveEmptyPane(remainingTabs: Int, paneCount: Int) -> Bool {
        remainingTabs == 0 && paneCount > 1
    }
    /// Keep a still-open selection. Otherwise choose the next tab, or the previous at the end.
    public static func selectionAfterClosing(_ id: UUID, selected: UUID?, orderedIDs: [UUID]) -> UUID? {
        guard let index = orderedIDs.firstIndex(of: id) else { return selected }
        var remaining = orderedIDs
        remaining.remove(at: index)
        if let selected, remaining.contains(selected) { return selected }
        return remaining.isEmpty ? nil : remaining[min(index, remaining.count - 1)]
    }
}
