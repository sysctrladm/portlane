import Foundation

/// An application-level exit decision, independent of the selected tab or pane.
public struct WorkspaceExitRisk: Equatable {
    public struct Activity: Equatable {
        public let phase: SessionPhase
        public let busy: Bool
        public let transferring: Bool
        public init(phase: SessionPhase, busy: Bool = false, transferring: Bool = false) {
            self.phase = phase; self.busy = busy; self.transferring = transferring
        }
        public var isActive: Bool {
            busy || transferring || [.pending, .opening, .running, .connected].contains(phase)
        }
    }
    public let sessionCount: Int
    public let transferCount: Int
    public init(_ activities: [Activity]) {
        sessionCount = activities.filter(\.isActive).count
        transferCount = activities.filter(\.transferring).count
    }
    public var requiresConfirmation: Bool { sessionCount > 0 }
    public var message: String {
        let sessions = sessionCount == 1 ? "1 active session" : "\(sessionCount) active sessions"
        let transfers = transferCount == 1 ? "1 file transfer is in progress." : "\(transferCount) file transfers are in progress."
        return "Portlane has \(sessions). Quitting will end active connections and may interrupt running commands."
            + (transferCount > 0 ? " \(transfers) Quitting may interrupt these transfers." : "")
    }
}
