import Foundation

/// Transport state only. Starting an SSH process is not proof of authentication.
public enum SessionPhase: String, Equatable {
    case pending, opening, running, connected, disconnected, failed
    public var title: String {
        switch self {
        case .pending: return "Pending"
        case .opening: return "Opening Session"
        case .running: return "Process Running"
        case .connected: return "Connected"
        case .disconnected: return "Disconnected"
        case .failed: return "Connection Failed"
        }
    }
    public static func terminal(started: Bool, launched: Bool, ended: Bool, serial: Bool, ready: Bool, failed: Bool) -> Self {
        if failed { return .failed }
        if ended { return .disconnected }
        if !started { return .pending }
        if !launched || (serial && !ready) { return .opening }
        return serial ? .connected : .running
    }
    public static func files(connected: Bool, busy: Bool, failed: Bool) -> Self {
        if connected { return .connected }
        if busy { return .opening }
        return failed ? .failed : .disconnected
    }
}

/// A file tab gets one automatic connection attempt. Explicit reconnect creates
/// a fresh session using the current host, never replays the old worker's operations.
public struct SFTPConnectionLifecycle: Equatable {
    public private(set) var phase: SessionPhase = .pending
    public init() {}
    public var connected: Bool { phase == .connected }
    public var reconnectAvailable: Bool { phase == .failed || phase == .disconnected }
    @discardableResult public mutating func begin() -> Bool {
        guard phase == .pending else { return false }
        phase = .opening; return true
    }
    @discardableResult public mutating func ready() -> Bool {
        guard phase == .opening else { return false }
        phase = .connected; return true
    }
    public mutating func end(failed: Bool = false) { phase = failed ? .failed : .disconnected }
}

/// The workspace needs only tab/menu state, not per-file progress or directory data.
public struct FileSessionSummary: Equatable {
    public let phase: SessionPhase
    public let busy, localLoading, hasLocalSelection, hasRemoteSelection, hidden, cancelled: Bool
    public init(phase: SessionPhase, busy: Bool, localLoading: Bool, hasLocalSelection: Bool, hasRemoteSelection: Bool, hidden: Bool, cancelled: Bool) {
        self.phase=phase; self.busy=busy; self.localLoading=localLoading; self.hasLocalSelection=hasLocalSelection; self.hasRemoteSelection=hasRemoteSelection; self.hidden=hidden; self.cancelled=cancelled
    }
}

/// Main-thread owner issues tokens; stale asynchronous completions are ignored.
public struct LatestRequest {
    private var current = UUID()
    public init() {}
    public mutating func begin() -> UUID { current=UUID(); return current }
    public func accepts(_ token: UUID) -> Bool { current == token }
    public mutating func invalidate() { current=UUID() }
}

/// Keep a presented route stable until its dismissal finishes, even when new requests arrive.
public struct DialogRouteGate<Route: Equatable> {
    public private(set) var active: Route?
    public init() {}
    public mutating func next(_ pending: [Route]) -> Route? {
        guard active == nil, let first=pending.first else { return nil }
        active=first; return first
    }
    public mutating func dismissed() { active=nil }
}
