import Foundation

/// Authentication/transport readiness, not a ping or inferred server health.
public enum ConnectionIndicator: Equatable {
    case connected, connecting, reconnecting, running, failed, disconnected

    public init(phase: SessionPhase, reconnecting: Bool) {
        switch phase {
        case .connected: self = .connected
        case .pending, .opening: self = reconnecting ? .reconnecting : .connecting
        case .running: self = .running
        case .failed: self = .failed
        case .disconnected: self = .disconnected
        }
    }

    public static func aggregate(_ indicators: [Self]) -> Self {
        for state: Self in [.connected, .reconnecting, .connecting, .running, .failed] {
            if indicators.contains(state) { return state }
        }
        return .disconnected
    }

    public var title: String {
        switch self {
        case .connected: return "Connected"
        case .connecting: return "Connecting"
        case .reconnecting: return "Reconnecting"
        case .running: return "Process Running (connection not verified)"
        case .failed: return "Connection Failed"
        case .disconnected: return "Disconnected"
        }
    }
    public static let diameter: CGFloat = InterfaceGlyph.connectionStatusDiameter
}
