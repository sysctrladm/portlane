import Foundation

/// A fresh OpenSSH master creates its private control socket only after SSH
/// authentication. No shell, command, subsystem or forwarding is requested.
public enum ConnectionProbe {
    public static func arguments(for host: Host, socketPath: String, savedPassword: Bool, defaultKeyFile: String = "") throws -> [String] {
        guard socketPath.hasPrefix("/"), !socketPath.contains("%"), !socketPath.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }), socketPath.utf8.count < 80 else {
            throw HostError.invalid("Invalid temporary SSH socket path.")
        }
        var base = try host.arguments(savedPassword: savedPassword, test: true, defaultKeyFile: defaultKeyFile)
        base.removeLast() // legacy test command, never executed by this probe
        // Replace the normal saved-password multiplexing restrictions with
        // this single-use, private control socket, not a reusable master.
        for option in ["ControlMaster=no", "ControlPath=none"] {
            if let index = base.firstIndex(of: option), index > 0, base[index - 1] == "-o" {
                base.removeSubrange((index - 1)...index)
            }
        }
        return ["-N", "-o", "ControlMaster=yes", "-o", "ControlPath=\(socketPath)",
                "-o", "ControlPersist=no", "-o", "ForkAfterAuthentication=no",
                "-o", "ClearAllForwardings=yes", "-o", "PermitLocalCommand=no",
                "-o", "RemoteCommand=none", "-o", "BatchMode=no"] + base
    }
}

/// Exit 255 is not evidence of password rejection. A new explicit reconnect
/// may try saved credentials; the broker delivers each secret only once.
public enum ReconnectPolicy {
    public static func resolve(_ previous: Host?, wasSaved: Bool, workspace: Workspace) throws -> Host? {
        guard let previous else{return nil}
        if let latest=workspace.hosts.first(where:{$0.id==previous.id}) {return latest}
        if wasSaved {throw HostError.invalid("The saved host no longer exists.")}
        return previous
    }
    public static func useSavedPassword(previouslyAllowed: Bool, usedSavedPassword: Bool, exitCode: Int32?, startupFailed: Bool) -> Bool {
        return previouslyAllowed
    }
}
