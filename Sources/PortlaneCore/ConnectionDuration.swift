import Foundation

/// Elapsed time is measured against a monotonic clock, not the wall clock.
public struct ConnectionDuration: Equatable {
    public private(set) var startedAt: TimeInterval?
    public init() {}
    public mutating func markConnected(at uptime: TimeInterval) {
        guard startedAt == nil, uptime.isFinite, uptime >= 0 else { return }
        startedAt = uptime
    }
    public mutating func reset() { startedAt = nil }
    public func display(at uptime: TimeInterval) -> String? {
        guard let start = startedAt, uptime.isFinite else { return nil }
        let seconds = Int(min(Double(Int32.max), max(0, uptime - start)))
        return String(format: "%02d:%02d:%02d", seconds / 3600, (seconds / 60) % 60, seconds % 60)
    }
}

/// The SSH client, not the remote terminal's output, signals authentication.
/// Only a private mkdtemp path and a fixed application-owned command are allowed.
public enum SSHConnectionMarker {
    public static let passwordAcceptedCommand = "\"$SSH_ASKPASS\" --portlane-password-accepted --local-command"
    public static func arguments(_ base: [String], markerPath: String) -> [String]? {
        guard markerPath.range(of: #"\A/tmp/portlane-ready\.[A-Za-z0-9]{8}/ready\z"#, options: .regularExpression) != nil,
              let end = base.firstIndex(of: "--") else { return nil }
        let options = Array(base[..<end])
        let localCommands = options.filter { $0.hasPrefix("LocalCommand=") }
        guard localCommands.isEmpty || localCommands == ["LocalCommand=" + passwordAcceptedCommand] else { return nil }
        // Explicit command-line options win over SSH config. No host/user data,
        // remote output or configurable local command is interpolated here.
        var command = "/usr/bin/touch \(markerPath) 2>/dev/null || :"
        if !localCommands.isEmpty { command += "; " + passwordAcceptedCommand }
        // Do not enable the interactive escape-command shell as a side effect.
        return ["-o", "PermitLocalCommand=yes", "-o", "LocalCommand=" + command,
                "-o", "EnableEscapeCommandline=no"] + base
    }
}
