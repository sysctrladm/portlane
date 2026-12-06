import AppKit
import Security
import Foundation
import Darwin
import PortlaneCore

enum Credentials {
    static let service = "com.portlane.client.ssh-password"
    static func query(_ host: PortlaneCore.Host) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: host.credentialAccount]
    }
    static func exists(_ host: PortlaneCore.Host) -> Bool {
        var q = query(host); q[kSecReturnAttributes as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        return SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess
    }
    static func password(for host: PortlaneCore.Host) throws -> String? {
        var q = query(host); q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        try check(status)
        guard let data = result as? Data, let value = String(data: data, encoding: .utf8) else { throw HostError.invalid("Could not read saved password.") }
        return value
    }
    static func save(_ password: String, for host: PortlaneCore.Host) throws {
        guard !password.isEmpty, !password.contains("\n"), !password.contains("\r"), !password.contains("\0") else { throw HostError.invalid("Enter a nonempty password without line breaks.") }
        let q = query(host); let data = Data(password.utf8)
        let status = SecItemUpdate(q as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var item = q; item[kSecValueData as String] = data; item[kSecAttrLabel as String] = "Portlane: \(host.name)"
            try check(SecItemAdd(item as CFDictionary, nil))
        } else { try check(status) }
    }
    static func remove(_ host: PortlaneCore.Host) throws {
        let status = SecItemDelete(query(host) as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }
    static func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else { throw HostError.invalid("Keychain: \(SecCopyErrorMessageString(status, nil) as String? ?? String(status))") }
    }
}

// One-use, per-session password transport. No password in argv, environment, or files.
// The helper cannot access Keychain; only the parent app reads credentials.
private func unixAddress(_ path: String) throws -> sockaddr_un {
    var address = sockaddr_un()
    let bytes = Array(path.utf8) + [0]
    guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else { throw HostError.invalid("Password socket path too long.") }
    address.sun_family = sa_family_t(AF_UNIX)
    address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
    withUnsafeMutableBytes(of: &address.sun_path) { destination in
        destination.copyBytes(from: bytes)
    }
    return address
}
private func socketError() -> Error { HostError.invalid("Password helper socket: \(String(cString: strerror(errno)))") }
private func configureSocket(_ fd: Int32) {
    var enabled: Int32 = 1
    _ = setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout<Int32>.size))
    var timeout = timeval(tv_sec: 3, tv_usec: 0)
    _ = setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
    _ = setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
}
private func readSocket(_ fd: Int32, limit: Int) -> Data? {
    var data = Data(); var buffer = [UInt8](repeating: 0, count: 1024)
    while true {
        let count = buffer.withUnsafeMutableBytes { recv(fd, $0.baseAddress, $0.count, 0) }
        if count == 0 { return data }
        if count < 0 { if errno == EINTR { continue }; return nil }
        if data.count + count > limit { return nil }
        data.append(contentsOf: buffer.prefix(count))
    }
}
private func writeSocket(_ fd: Int32, _ data: Data) -> Bool {
    data.withUnsafeBytes { bytes in
        var offset = 0
        while offset < bytes.count {
            let count = send(fd, bytes.baseAddress!.advanced(by: offset), bytes.count-offset, 0)
            if count < 0 && errno == EINTR { continue }
            guard count > 0 else { return false }; offset += count
        }
        return true
    }
}
final class PasswordBroker {
    let path: String
    let token = UUID().uuidString + UUID().uuidString
    let expected: String
    private let queue = DispatchQueue(label:"com.portlane.password-broker")
    private let source: DispatchSourceRead
    private var secret: Data?
    init(password: String, expected: String) throws {
        guard !password.isEmpty, !password.contains("\n"), !password.contains("\r"), !password.contains("\0"), password.utf8.count <= 4096 else { throw HostError.invalid("Invalid password for automatic authentication.") }
        self.expected = expected
        self.secret = Data(password.utf8)
        var template = Array("/tmp/portlane.XXXXXXXX".utf8CString)
        guard let dir = template.withUnsafeMutableBufferPointer({ ptr -> String? in
            guard let value = mkdtemp(ptr.baseAddress!) else { return nil }; return String(cString:value)
        }) else { throw socketError() }
        path = dir + "/ask"
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { try? FileManager.default.removeItem(atPath:dir); throw socketError() }
        do {
            var address = try unixAddress(path)
            let bound = withUnsafePointer(to:&address) { $0.withMemoryRebound(to:sockaddr.self,capacity:1) { Darwin.bind(fd,$0,socklen_t(MemoryLayout<sockaddr_un>.size)) } }
            guard bound == 0, chmod(path, 0o600) == 0, listen(fd, 4) == 0 else { throw socketError() }
            let flags = fcntl(fd, F_GETFL)
            guard flags >= 0, fcntl(fd, F_SETFL, flags | O_NONBLOCK) == 0, fcntl(fd,F_SETFD,FD_CLOEXEC) == 0 else { throw socketError() }
        } catch { Darwin.close(fd); try? FileManager.default.removeItem(atPath:dir); throw error }
        source = DispatchSource.makeReadSource(fileDescriptor:fd,queue:queue)
        source.setCancelHandler { Darwin.close(fd); try? FileManager.default.removeItem(atPath:dir) }
        source.setEventHandler { [weak self] in self?.acceptOne(fd) }
        source.resume()
        queue.asyncAfter(deadline:.now()+120) { [weak self] in self?.secret = nil; self?.source.cancel() }
    }
    private func acceptOne(_ listener: Int32) {
        let fd = accept(listener,nil,nil)
        guard fd >= 0 else { return }
        defer { Darwin.close(fd) }
        _ = fcntl(fd, F_SETFL, 0); _ = fcntl(fd,F_SETFD,FD_CLOEXEC)
        configureSocket(fd)
        var uid: uid_t = 0; var gid: gid_t = 0
        guard getpeereid(fd,&uid,&gid) == 0, uid == getuid(),
              let request = readSocket(fd,limit:4096), request == Data((token+"\n"+expected).utf8), let data = secret else { return }
        secret = nil
        _ = writeSocket(fd,data)
        source.cancel()
    }
    func stop() { source.cancel(); queue.async { [weak self] in self?.secret = nil } }
    deinit { source.cancel() }
    func environment(_ env: inout [String:String], helper: String) {
        env["SSH_ASKPASS"] = helper; env["SSH_ASKPASS_REQUIRE"] = "force"
        env["PORTLANE_ASKPASS"] = "1"; env["PORTLANE_ASKPASS_SOCKET"] = path
        env["PORTLANE_ASKPASS_TOKEN"] = token; env["PORTLANE_ASKPASS_EXPECTED"] = expected
    }
    static func request(path: String, token: String, prompt: String) -> String? {
        guard var address = try? unixAddress(path) else { return nil }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0); guard fd >= 0 else { return nil }
        defer { Darwin.close(fd) }; configureSocket(fd)
        let result = withUnsafePointer(to:&address) { $0.withMemoryRebound(to:sockaddr.self,capacity:1) { Darwin.connect(fd,$0,socklen_t(MemoryLayout<sockaddr_un>.size)) } }
        guard result == 0, writeSocket(fd,Data((token+"\n"+prompt).utf8)) else { return nil }
        _ = shutdown(fd,SHUT_WR)
        guard let data = readSocket(fd,limit:4096), !data.isEmpty else { return nil }
        return String(data:data,encoding:.utf8)
    }
}

// The bundled executable is invoked by OpenSSH in helper mode, not as a second workspace.
// Unknown prompts (including host-key checks) always require explicit user input.
enum AskPass {
    static func selfTest() throws {
        let sample = "portlane-test-secret-" + UUID().uuidString
        let prompt = "test@127.0.0.1's password:"
        let broker = try PasswordBroker(password:sample,expected:prompt)
        defer { broker.stop() }
        guard PasswordBroker.request(path:broker.path,token:"incorrect",prompt:prompt) == nil else { throw HostError.invalid("Broker accepted an incorrect token.") }
        guard PasswordBroker.request(path:broker.path,token:broker.token,prompt:"Another password:") == nil else { throw HostError.invalid("Broker accepted an incorrect prompt.") }
        let child = Process(); let pipe = Pipe()
        guard let executable = Bundle.main.executableURL else { throw HostError.invalid("Missing helper executable.") }
        child.executableURL = executable; child.arguments = [prompt+" "]
        var env = ProcessInfo.processInfo.environment; env.removeValue(forKey:"SSH_ASKPASS_PROMPT")
        broker.environment(&env,helper:executable.path); env["PORTLANE_ASKPASS_TEST"] = "1"; child.environment = env
        child.standardOutput = pipe; child.standardError = FileHandle.standardError
        try child.run(); child.waitUntilExit()
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        guard child.terminationStatus == 0, output == Data((sample+"\n").utf8) else { throw HostError.invalid("Askpass helper did not return the test password.") }
        guard PasswordBroker.request(path:broker.path,token:broker.token,prompt:prompt) == nil else { throw HostError.invalid("Broker allowed password reuse.") }
        print("Password helper self-test passed (wrong token, wrong prompt, real child process, one-use delivery).")
    }
    @MainActor static func run() -> Int32 {
        let env = ProcessInfo.processInfo.environment
        let prompt = CommandLine.arguments.dropFirst().first ?? "SSH authentication"
        let trimmed = prompt.trimmingCharacters(in:.whitespacesAndNewlines)
        let hint = env["SSH_ASKPASS_PROMPT"] ?? ""
        if hint != "confirm", hint != "none", trimmed == env["PORTLANE_ASKPASS_EXPECTED"],
           let path = env["PORTLANE_ASKPASS_SOCKET"], let token = env["PORTLANE_ASKPASS_TOKEN"],
           let password = PasswordBroker.request(path:path,token:token,prompt:trimmed) {
            FileHandle.standardOutput.write(Data((password+"\n").utf8)); return 0
        }
        if env["PORTLANE_ASKPASS_TEST"] == "1" { return 1 }
        let app = NSApplication.shared; app.setActivationPolicy(.accessory); app.activate(ignoringOtherApps:true)
        let alert = NSAlert(); alert.messageText = "Portlane — SSH"; alert.informativeText = prompt
        if hint == "none" { alert.addButton(withTitle:"OK"); _ = alert.runModal(); return 0 }
        let confirm = hint == "confirm" || prompt.lowercased().contains("yes/no") || prompt.lowercased().contains("continue connecting")
        let input: NSTextField = confirm ? NSTextField(frame:NSRect(x:0,y:0,width:320,height:24)) : NSSecureTextField(frame:NSRect(x:0,y:0,width:320,height:24))
        if confirm { input.placeholderString = "Type the required response after verifying the fingerprint" }
        alert.accessoryView = input; alert.window.initialFirstResponder = input
        alert.addButton(withTitle:"Continue"); alert.addButton(withTitle:"Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return 1 }
        FileHandle.standardOutput.write(Data((input.stringValue+"\n").utf8)); return 0
    }
}
