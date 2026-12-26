import Foundation

public enum Authentication: String, Codable, CaseIterable, Identifiable {
    case automatic, defaultKey, key, agent, password
    public var id: String { rawValue }
    public var title: String {
        switch self { case .automatic: return "Automatic"; case .password: return "Password"; case .defaultKey: return "Default Key File"; case .key: return "Custom Key File"; case .agent: return "SSH Agent" }
    }
}

public struct Host: Codable, Identifiable, Equatable {
    public var id: UUID
    public var name: String
    public var address: String
    public var port: Int
    public var username: String
    public var folder: String
    public var identityFile: String
    public var jumpHost: String
    public var authentication: Authentication?
    public var rememberPassword: Bool?
    public var serial: SerialProfile?
    public var terminalTheme: String?
    public var terminalFont: String?
    public var terminalFontSize: Double?
    public var authMode: Authentication { authentication ?? (identityFile.isEmpty ? .automatic : .key) }
    public init(id: UUID = UUID(), name: String = "", address: String = "", port: Int = 22, username: String = "", folder: String = "", identityFile: String = "", jumpHost: String = "", authentication: Authentication? = nil) {
        self.id = id; self.name = name; self.address = address; self.port = port; self.username = username; self.folder = folder; self.identityFile = identityFile; self.jumpHost = jumpHost; self.authentication = authentication
    }
    public var fingerprint: String { if let serial { return "serial:\(serial.device):\(serial.baud):\(serial.bits):\(serial.parity):\(serial.stops):\(serial.flow):\(serial.echo):\(serial.ending):\(serial.encoding ?? 0):\(serial.dtr ?? 0):\(serial.rts ?? 0)" }; return "\(username)@\(address.lowercased()):\(port)" }
    public func validate() throws {
        guard name.utf8.count <= 1024, folder.utf8.count <= 4096, folder.split(separator: "/").count <= 32, address.utf8.count <= 1024, username.utf8.count <= 256, identityFile.utf8.count <= 4096, jumpHost.utf8.count <= 1024 else { throw HostError.invalid("Host fields exceed supported limits.") }
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !name.hasControls, !folder.hasControls, folder.isEmpty || folder.split(separator: "/").joined(separator: "/") == folder else { throw HostError.invalid("Enter a valid display name and folder.") }
        if let serial { try serial.validate(); guard terminalFontSize.map({ $0.isFinite && (10...24).contains($0) }) ?? true else { throw HostError.invalid("Invalid terminal font size.") }; return }
        guard !address.hasControls, address.range(of: "^[A-Za-z0-9_:%.][A-Za-z0-9_.:%-]*$", options: .regularExpression) != nil else { throw HostError.invalid("Invalid hostname or IP address: \(address)") }
        guard (1...65535).contains(port) else { throw HostError.invalid("Port must be 1–65535.") }
        guard !username.hasControls, username.isEmpty || username.range(of: "^[A-Za-z0-9_][A-Za-z0-9_.@-]*$", options: .regularExpression) != nil else { throw HostError.invalid("Invalid SSH username.") }
        guard terminalFontSize.map({ $0.isFinite && (10...24).contains($0) }) ?? true else { throw HostError.invalid("Invalid terminal font size.") }
        guard !identityFile.hasControls, !identityFile.contains("%") else { throw HostError.invalid("Invalid identity file path.") }
        guard !jumpHost.hasControls, jumpHost.isEmpty || jumpHost.range(of: "^[A-Za-z0-9_][A-Za-z0-9_.@:\\[\\]%-]*$", options: .regularExpression) != nil else { throw HostError.invalid("Invalid jump host. Use user@host:port or an SSH alias.") }
    }
    // Bound to the actual endpoint as well as the stable local host ID. Not a secret.
    public var credentialAccount: String { "\(id.uuidString)|\(fingerprint)" }
    public var passwordPrompt: String? {
        guard serial == nil, !username.isEmpty, jumpHost.isEmpty, [.password, .automatic].contains(authMode) else { return nil }
        return "\(username)@\(address)'s password:"
    }
    public func arguments(sftp: Bool = false, savedPassword: Bool = false, test: Bool = false, allowAgentForwarding: Bool = false, allowX11Forwarding: Bool = false, allowConfiguredForwarding: Bool = false, defaultKeyFile: String = "") throws -> [String] {
        try validate()
        guard serial == nil else { throw HostError.invalid("Serial profiles do not support SSH or SFTP.") }
        // Arguments go directly to OpenSSH, never through a shell. Keep host-key checks enabled.
        var result = ["-o", "StrictHostKeyChecking=ask", "-o", "ForwardAgent=\(!sftp && !test && allowAgentForwarding ? "yes" : "no")", "-o", "ForwardX11=\(!sftp && !test && allowX11Forwarding ? "yes" : "no")", "-o", "ForwardX11Trusted=no", "-o", "PermitLocalCommand=no", "-o", "ClearAllForwardings=\(!sftp && !test && allowConfiguredForwarding ? "no" : "yes")", "-o", "ServerAliveInterval=30", "-o", "ServerAliveCountMax=3", "-o", "ConnectTimeout=15", sftp ? "-P" : "-p", String(port)]
        if !test { result += ["-o", "ControlMaster=no", "-o", "ControlPath=none", "-o", "ControlPersist=no"] }
        if authMode == .password {
            result += ["-o", "PubkeyAuthentication=no", "-o", "PreferredAuthentications=password,keyboard-interactive"]
            if savedPassword && passwordPrompt != nil {
                result += ["-F", "/dev/null", "-o", "HostName=\(address)"]
                result += ["-o", "KbdInteractiveAuthentication=no", "-o", "NumberOfPasswordPrompts=1", "-o", "ControlMaster=no", "-o", "ControlPath=none"]
            }
        } else if authMode == .agent {
            result += ["-o", "PreferredAuthentications=publickey", "-o", "IdentitiesOnly=no"]
        } else if authMode == .defaultKey || authMode == .key || (authMode == .automatic && !identityFile.isEmpty) {
            let path = authMode == .defaultKey ? defaultKeyFile : identityFile
            if authMode != .key { try SSHKeyFiles.validateReadable(path) }
            result += ["-i", (path as NSString).expandingTildeInPath]
            if authMode == .key || authMode == .defaultKey { result += ["-o", "IdentitiesOnly=yes", "-o", "PreferredAuthentications=publickey"] }
        }
        if !jumpHost.isEmpty { result += ["-J", jumpHost] }
        if !sftp { result += [test ? "-T" : "-tt"] }
        if !username.isEmpty { result += ["-o", "User=\(username)"] }
        result += ["--", sftp && address.contains(":") ? "[\(address)]" : address]
        if test && !sftp { result += ["true"] }
        return result
    }
}
private extension String { var hasControls: Bool { unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) } } }
public enum HostError: LocalizedError { case invalid(String); public var errorDescription: String? { if case let .invalid(s) = self { return s }; return nil } }
public struct Workspace: Codable, Equatable {
    public var version: Int = 1
    public var hosts: [Host] = []
    public var folders: [String] = []
    public init(hosts: [Host] = [], folders: [String] = []) { self.hosts = hosts; self.folders = folders }
    public func validated() throws -> Workspace {
        guard hosts.count <= 20000, folders.count <= 20000 else { throw HostError.invalid("Workspace exceeds supported limits.") }
        guard version == 1 else { throw HostError.invalid("Unsupported workspace format version.") }
        guard Set(hosts.map(\.id)).count == hosts.count else { throw HostError.invalid("Duplicate host identifiers.") }
        guard folders.allSatisfy({ !$0.hasControls && $0.utf8.count <= 4096 && $0.split(separator: "/").count <= 32 && !$0.isEmpty && $0.split(separator: "/").joined(separator: "/") == $0 }) else { throw HostError.invalid("Invalid folder name.") }
        for host in hosts { try host.validate() }
        return self
    }
}
public enum HostFormat: String, CaseIterable, Identifiable { case json = "Portlane JSON", csv = "CSV", ssh = "OpenSSH config"; public var id: String { rawValue }; public var ext: String { self == .json ? "json" : self == .csv ? "csv" : "config" } }
public enum Transfer {
    public static func decode(_ data: Data, format: HostFormat) throws -> Workspace {
        guard data.count <= 64 * 1024 * 1024 else { throw HostError.invalid("Import exceeds 64 MiB.") }
        if format == .json { return try JSONDecoder().decode(Workspace.self, from: data).validated() }
        guard var text = String(data: data, encoding: .utf8) else { throw HostError.invalid("Expected UTF-8 text.") }
        if text.first == "\u{FEFF}" { text.removeFirst() }
        return try (format == .csv ? csvDecode(text) : sshDecode(text)).validated()
    }
    public static func encode(_ workspace: Workspace, format: HostFormat, spreadsheetSafe: Bool = false) throws -> Data {
        _ = try workspace.validated()
        if format == .json { let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; let data=try e.encode(workspace);guard data.count<=64*1024*1024 else {throw HostError.invalid("Workspace exceeds 64 MiB.")};return data }
        if format == .csv {
            let headers = ["name","address","port","username","folder","identityFile","jumpHost","authentication","serialProfile","rememberPassword"]
            let lines = try workspace.hosts.map { h in
                let serial = try h.serial.map { try JSONEncoder().encode($0).base64EncodedString() } ?? ""
                return [h.name,h.address,String(h.port),h.username,h.folder,h.identityFile,h.jumpHost,h.authentication?.rawValue ?? "",serial,h.rememberPassword.map { $0 ? "true" : "false" } ?? ""].map { value in
                    let trimmed=value.trimmingCharacters(in:.whitespacesAndNewlines)
                    let dangerous=trimmed.first.map{ "=+-@".contains($0) } ?? false
                    let safe=spreadsheetSafe && dangerous ? "'"+value : value
                    return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
                }.joined(separator: ",") }
            return Data(([headers.joined(separator: ",")] + lines).joined(separator: "\r\n").utf8)
        }
        var used = Set<String>()
        let blocks = workspace.hosts.filter { $0.serial == nil }.map { h -> String in
            var alias = h.name.lowercased().replacingOccurrences(of: "[^a-z0-9_-]", with: "-", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
            if alias.isEmpty { alias = "host" }
            let base = alias; var i = 2
            while !used.insert(alias).inserted { alias = "\(base)-\(i)"; i += 1 }
            var lines = ["Host \(alias)", "    HostName \(h.address)", "    Port \(h.port)"]
            if !h.username.isEmpty { lines.append("    User \(h.username)") }
            if !h.identityFile.isEmpty { lines.append("    IdentityFile \"\(h.identityFile.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\""))\"") }
            if !h.jumpHost.isEmpty { lines.append("    ProxyJump \(h.jumpHost)") }
            return lines.joined(separator: "\n")
        }
        return Data((blocks.joined(separator: "\n\n") + "\n").utf8)
    }
    // RFC 4180-style quoted fields, including escaped quotes and embedded line breaks.
    static func csvRows(_ text: String) throws -> [[String]] {
        let chars = Array(text.unicodeScalars); var rows: [[String]] = []; var row: [String] = []; var field = ""; var quoted = false; var closed = false; var i = 0
        while i < chars.count {
            let c = chars[i]
            if quoted {
                if c == "\"" { if i+1 < chars.count && chars[i+1] == "\"" { field += "\""; i += 1 } else { quoted = false; closed = true } }
                else { field.unicodeScalars.append(c) }
            } else if c == "," { row.append(field); field = ""; closed = false }
            else if c == "\n" || c == "\r" { row.append(field); rows.append(row); row = []; field = ""; closed = false; if c == "\r" && i+1 < chars.count && chars[i+1] == "\n" { i += 1 } }
            else if c == "\"" && field.isEmpty && !closed { quoted = true }
            else { guard !closed && c != "\"" else { throw HostError.invalid("Invalid CSV quoting.") }; field.unicodeScalars.append(c) }
            i += 1
        }
        guard !quoted else { throw HostError.invalid("Unclosed CSV quote.") }
        if !field.isEmpty || !row.isEmpty || closed { row.append(field); rows.append(row) }
        return rows.filter { !$0.allSatisfy(\.isEmpty) }
    }
    static func csvDecode(_ text: String) throws -> Workspace {
        let rows = try csvRows(text); guard let header = rows.first else { throw HostError.invalid("Empty CSV.") }
        let keys = header.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        guard keys.contains("name"), keys.contains("address"), Set(keys).count == keys.count else { throw HostError.invalid("CSV requires unique name and address columns.") }
        let hosts = try rows.dropFirst().enumerated().map { index, row -> Host in
            guard row.count == keys.count else { throw HostError.invalid("Wrong number of columns on CSV row \(index+2).") }
            let d = Dictionary(uniqueKeysWithValues: zip(keys,row)); let p = d["port"] ?? ""
            guard p.isEmpty || Int(p) != nil else { throw HostError.invalid("Invalid CSV port on row \(index+2).") }
            let auth = d["authentication"] ?? ""
            guard auth.isEmpty || Authentication(rawValue:auth) != nil else { throw HostError.invalid("Invalid authentication mode on CSV row \(index+2).") }
            var host = Host(name:d["name"] ?? "",address:d["address"] ?? "",port:Int(p) ?? 22,username:d["username"] ?? "",folder:d["folder"] ?? "",identityFile:d["identityfile"] ?? "",jumpHost:d["jumphost"] ?? "",authentication:Authentication(rawValue:auth))
            if let value=d["rememberpassword"],!value.isEmpty {guard value=="true" || value=="false" else {throw HostError.invalid("Invalid password-saving preference in CSV.")};host.rememberPassword=value=="true"}
            if let value = d["serialprofile"], !value.isEmpty {
                guard let data = Data(base64Encoded:value) else { throw HostError.invalid("Invalid serial profile in CSV.") }
                host.serial = try JSONDecoder().decode(SerialProfile.self,from:data)
            }
            return host
        }
        return Workspace(hosts: hosts, folders: Array(Set(hosts.map(\.folder).filter { !$0.isEmpty })).sorted())
    }
    // Deliberately import literal Host blocks only. Never evaluate Match, Include or commands.
    static func sshDecode(_ text: String) throws -> Workspace {
        var hosts: [Host] = []; var aliases: [String] = []; var values: [String:String] = [:]
        func flush() throws {
            for alias in aliases {
                let p = values["port"] ?? "22"; guard let port = Int(p) else { throw HostError.invalid("Invalid port for \(alias).") }
                let identity = values["identityfile"] ?? ""
                let jump = values["proxyjump"] ?? ""
                hosts.append(Host(name:alias,address:values["hostname"] ?? alias,port:port,username:values["user"] ?? "",identityFile:identity.lowercased() == "none" ? "" : identity,jumpHost:jump.lowercased() == "none" ? "" : jump))
            }
        }
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in:.whitespaces); if line.isEmpty || line.hasPrefix("#") { continue }
            guard let cut = line.firstIndex(where: { $0.isWhitespace || $0 == "=" }) else { continue }
            let key = line[..<cut].lowercased(); let rest = String(line[cut...]).trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn:"=")))
            if key == "host" || key == "match" {
                try flush(); values = [:]; aliases = []
                if key == "host" { aliases = rest.split(separator:"#",maxSplits:1).first?.split(whereSeparator: \.isWhitespace).map(String.init).filter { !$0.contains("*") && !$0.contains("?") && !$0.hasPrefix("!") } ?? [] }
            } else if !aliases.isEmpty && ["hostname","port","user","identityfile","proxyjump"].contains(key) && values[key] == nil {
                let value = rest.hasPrefix("\"") && rest.hasSuffix("\"") ? String(rest.dropFirst().dropLast()) : String(rest.split(separator:"#",maxSplits:1).first ?? "").trimmingCharacters(in:.whitespaces)
                values[key] = value
            }
        }
        try flush(); guard !hosts.isEmpty else { throw HostError.invalid("No literal Host entries found.") }; return Workspace(hosts:hosts)
    }
    public static func merge(_ existing: Workspace, incoming: Workspace, replace: Bool) -> Workspace {
        var result = existing
        var lookup:[String:Int]=[:]
        for (i,host) in result.hosts.enumerated() where lookup[host.fingerprint] == nil {lookup[host.fingerprint]=i}
        for var host in incoming.hosts {
            if let i = lookup[host.fingerprint] { if replace { host.id = result.hosts[i].id; result.hosts[i] = host }; continue }
            host.id = UUID(); lookup[host.fingerprint]=result.hosts.count; result.hosts.append(host)
        }
        var seenFolders=Set<String>();result.folders=(result.folders + incoming.folders + incoming.hosts.map(\.folder).filter { !$0.isEmpty }).filter{seenFolders.insert($0).inserted}
        return result
    }
}
