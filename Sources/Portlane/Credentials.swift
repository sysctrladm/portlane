import AppKit
import Foundation
import Darwin
import PortlaneCore

enum Credentials {
    private static var accounts=Set<String>()
    private static var workspaceVerified=false
    private static var liveAccounts:[UUID:String]=[:]
    private static var revisions:[String:UUID]=[:]
    private static var staged = PendingHostPasswords()
    private static var expiryTimer: Timer?
    static func clearStaged() { staged.clear(); expiryTimer?.invalidate(); expiryTimer=nil }
    static func saveExplicitPassword(_ password:String, for host:PortlaneCore.Host) throws {
        guard accounts.contains(host.credentialAccount), host.passwordPrompt != nil, host.rememberPassword != false else {throw HostError.invalid("Host is not eligible for saved password authentication.")}
        guard PendingHostPasswords.valid(password) else {throw HostError.invalid("Invalid password.")}
        try LocalVault.shared.save(password,account:host.credentialAccount)
        staged.remove(host.credentialAccount)
        revisions[host.credentialAccount]=UUID()
    }
    static func synchronize(_ workspace:Workspace) {
        workspaceVerified=true
        let next=Set(workspace.hosts.filter{$0.passwordPrompt != nil && $0.rememberPassword != false}.map(\.credentialAccount))
        for account in accounts.subtracting(next) {revisions[account]=UUID()}
        accounts=next;staged.retain(accounts:next)
        liveAccounts=Dictionary(workspace.hosts.map{($0.id, next.contains($0.credentialAccount) ? $0.credentialAccount : "")},uniquingKeysWith:{first,_ in first})
        pruneObsolete()
    }
    static func pruneObsolete() {
        guard workspaceVerified else{return}
        do {try LocalVault.shared.pruneObsolete(liveAccounts)} catch {Diagnostics.shared.record(.credentialWriteFailed,.error)}
    }
    static func isCurrent(_ host:PortlaneCore.Host,revision:UUID?)->Bool { accounts.contains(host.credentialAccount) && revisions[host.credentialAccount]==revision }
    static func revision(for host:PortlaneCore.Host)->UUID? {revisions[host.credentialAccount]}
    static func exists(_ host:PortlaneCore.Host)->Bool {host.serial == nil && LocalVault.shared.has(host.credentialAccount)}
    static func mayHaveCredential(_ host:PortlaneCore.Host)->Bool {host.serial == nil && LocalVault.shared.mayHave(host.credentialAccount)}
    // Never switch a host with custom trust sources or proxies into the isolated
    // password transport merely to enable saving. Leave it in native SSH mode.
    static func standardDirectTrust(_ host:PortlaneCore.Host)->Bool {
        guard let helper=Bundle.main.executableURL?.path,let base=try? host.arguments(),host.passwordPrompt != nil else{return false}
        let configured=HostKeyVerification.arguments(base,helper:helper,host:host)
        return configured.contains(where:{$0.hasPrefix("KnownHostsCommand=")})
    }
    static func password(for host:PortlaneCore.Host,standardTrust:Bool)throws->String? {
        guard host.passwordPrompt != nil,host.rememberPassword != false, LocalVault.shared.created,standardTrust else{return nil}
        guard try VaultConnectionUnlock.mayUseVault(existed:true,accepted:LocalVault.shared.ensureUnlocked(createIfMissing:false)) else{return nil}
        return try LocalVault.shared.password(host.credentialAccount)
    }
    // The deletion checkbox authorizes cleanup. A locked vault does not block
    // workspace edits; the request is recorded after the workspace commit.
    static func remove(_ host:PortlaneCore.Host)throws {
        guard host.serial == nil else{return}
        staged.remove(host.credentialAccount);revisions[host.credentialAccount]=UUID()
        try LocalVault.shared.deferRemoval(host.credentialAccount)
        if workspaceVerified {try LocalVault.shared.pruneObsolete(liveAccounts)}
    }
    static func broker(for host:PortlaneCore.Host,useSaved:Bool,standardTrust:Bool,sessionID:UUID?=nil)throws->PasswordBroker? {
        guard let expected=host.passwordPrompt,host.rememberPassword != false,accounts.contains(host.credentialAccount),standardTrust else{return nil}
        guard LocalVault.shared.unlocked else {throw VaultUnlockError.cancelled}
        guard accounts.contains(host.credentialAccount) else {throw HostError.invalid("Host settings changed while unlocking. Reconnect using the current host.")}
        pruneObsolete()
        let account=host.credentialAccount,epoch=LocalVault.shared.epoch,revision=revisions[account]
        let stagedPassword = staged.take(for:account,now:ProcessInfo.processInfo.systemUptime)
        let draft = useSaved ? stagedPassword : nil
        let secret=try draft ?? (useSaved ? LocalVault.shared.password(account):nil)
        Diagnostics.shared.record(secret == nil ? .credentialMissing:.credentialFound,.debug,sessionID:sessionID)
        if host.authMode == .automatic {
            // Preserve native negotiation; never install the password-only success hook.
            return try secret.map { try PasswordBroker(password:$0,expected:expected) }
        }
        return try PasswordBroker(password:secret,expected:expected,saveInitial:draft != nil,onAuthenticated:{candidate in
            DispatchQueue.main.async {
                guard accounts.contains(account),LocalVault.shared.epoch==epoch,revisions[account]==revision else{return}
                do {try LocalVault.shared.save(candidate,account:account);revisions[account]=UUID()}
                catch {Diagnostics.shared.record(.credentialWriteFailed,.error,sessionID:sessionID);PortlaneModal.notice(title:"Password Not Saved",message:"SSH authentication succeeded, but the vault could not save the password. The connection remains open.")}
            }
        })
    }
}

// One-use, per-session password transport. No password in argv, environment, or files.
// The helper cannot access the vault; only the parent app reads credentials.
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
    private let queue = DispatchQueue(label:"\(ApplicationIdentity.bundleIdentifier).password-broker")
    private let source: DispatchSourceRead
    private var secret: Data?
    private var pending=PasswordAcceptance()
    private var ambiguous=false
    private var sawPasswordPrompt=false
    private let onAuthenticated: ((String)->Void)?
    private let dialogHandler: ((String)->String?)?
    var hasSavedPassword:Bool { initialSecret }
    private let initialSecret:Bool
    private let saveInitial:Bool
    private var lockObserver:NSObjectProtocol?
    init(password: String?, expected: String, saveInitial:Bool = false, onAuthenticated: ((String)->Void)? = nil, dialogHandler: ((String)->String?)? = nil) throws {
        if let password {guard !password.isEmpty, password.utf8.count <= 4096, AuthenticationPrompt.validResponse(password) else {throw HostError.invalid("Invalid password for automatic authentication.")}}
        self.expected = expected
        self.secret = password.map{Data($0.utf8)}
        self.initialSecret=password != nil
        self.saveInitial=saveInitial
        self.onAuthenticated=onAuthenticated
        self.dialogHandler=dialogHandler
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
        if onAuthenticated != nil {lockObserver=NotificationCenter.default.addObserver(forName:LocalVault.didLock,object:nil,queue:nil){[weak self] _ in self?.stop()}}
        if dialogHandler == nil { queue.asyncAfter(deadline:.now()+300) { [weak self] in self?.secret = nil; self?.pending.cancel(); self?.source.cancel() } }
    }
    private func acceptOne(_ listener: Int32) {
        let fd = accept(listener,nil,nil)
        guard fd >= 0 else { return }
        defer { Darwin.close(fd) }
        _ = fcntl(fd, F_SETFL, 0); _ = fcntl(fd,F_SETFD,FD_CLOEXEC)
        configureSocket(fd)
        var uid: uid_t = 0; var gid: gid_t = 0
        guard getpeereid(fd,&uid,&gid)==0,uid==getuid(),let request=readSocket(fd,limit:dialogHandler == nil ? 8192 : 65536),let text=String(data:request,encoding:.utf8) else{return}
        let prefix=token+"\n"
        guard text.hasPrefix(prefix) else{return}
        let command=String(text.dropFirst(prefix.count))
        if let dialogHandler {
            if let result=dialogHandler(command) { _ = writeSocket(fd,Data(result.utf8)) }
        } else if command==expected {
            // A new exact password prompt means any previous attempt failed.
            sawPasswordPrompt=true;pending.attempt(nil,save:false)
            guard let data=secret else{return};secret=nil
            if !writeSocket(fd,data) {pending.cancel()}
            else if saveInitial && !ambiguous {pending.attempt(String(data:data,encoding:.utf8),save:true)}
            if onAuthenticated==nil {source.cancel()}
        } else if onAuthenticated != nil, command=="invalidate" {
            if sawPasswordPrompt {ambiguous=true;pending.attempt(nil,save:false);secret=nil};_ = writeSocket(fd,Data("ok".utf8))
        } else if onAuthenticated != nil, command.hasPrefix("candidate\n"+expected+"\n") {
            let value=String(command.dropFirst(("candidate\n"+expected+"\n").count))
            pending.attempt(value,save:!ambiguous);_ = writeSocket(fd,Data("ok".utf8))
        } else if onAuthenticated != nil,command=="authenticated" {
            let value=pending.authenticated();secret=nil;_ = writeSocket(fd,Data("ok".utf8));source.cancel()
            if let value {onAuthenticated?(value)}
        }
    }
    func stop() { source.cancel(); queue.async { [weak self] in self?.secret = nil;self?.pending.cancel() } }
    deinit { if let lockObserver {NotificationCenter.default.removeObserver(lockObserver)};source.cancel() }
    func environment(_ env: inout [String:String], helper: String) {
        env["SSH_ASKPASS"] = helper; env["SSH_ASKPASS_REQUIRE"] = "force"
        env["PORTLANE_ASKPASS"] = "1"; env["PORTLANE_ASKPASS_SOCKET"] = path
        env["PORTLANE_ASKPASS_TOKEN"] = token; env["PORTLANE_ASKPASS_EXPECTED"] = expected
        if onAuthenticated != nil {env["PORTLANE_ASKPASS_VAULT"]="1"}
    }
    // The hook is set only on isolated, password-only direct SSH sessions.
    // It executes locally after successful authentication; no remote output is parsed.
    func arguments(_ base:[String],helper:String)->[String] {
        guard onAuthenticated != nil else{return base}
        return ["-o","PermitLocalCommand=yes","-o","LocalCommand="+SSHConnectionMarker.passwordAcceptedCommand,"-o","EnableEscapeCommandline=no","-o","NumberOfPasswordPrompts=3","-o","PreferredAuthentications=password","-o","PasswordAuthentication=yes","-o","KbdInteractiveAuthentication=no","-o","GSSAPIAuthentication=no","-o","HostbasedAuthentication=no"]+base
    }
    static func request(path: String, token: String, prompt: String, timeout: Int = 3) -> String? {
        guard var address = try? unixAddress(path) else { return nil }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0); guard fd >= 0 else { return nil }
        defer { Darwin.close(fd) }; configureSocket(fd)
        var receiveTimeout = timeval(tv_sec: timeout, tv_usec: 0)
        _ = setsockopt(fd,SOL_SOCKET,SO_RCVTIMEO,&receiveTimeout,socklen_t(MemoryLayout<timeval>.size))
        let result = withUnsafePointer(to:&address) { $0.withMemoryRebound(to:sockaddr.self,capacity:1) { Darwin.connect(fd,$0,socklen_t(MemoryLayout<sockaddr_un>.size)) } }
        guard result == 0, writeSocket(fd,Data((token+"\n"+prompt).utf8)) else { return nil }
        _ = shutdown(fd,SHUT_WR)
        guard let data = readSocket(fd,limit:timeout == 3 ? 4096 : 32768), !data.isEmpty else { return nil }
        return String(data:data,encoding:.utf8)
    }
}

// The bundled executable is invoked by OpenSSH in helper mode, not as a second workspace.
// Unknown prompts (including host-key checks) always require explicit user input.
enum AskPass {
    private final class AcceptedPasswordTestCapture: @unchecked Sendable {var value:String?}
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
        let signal=DispatchSemaphore(value:0)
        let capture=AcceptedPasswordTestCapture()
        let pending=try PasswordBroker(password:nil,expected:prompt,onAuthenticated:{value in capture.value=value;signal.signal()})
        defer{pending.stop()}
        guard PasswordBroker.request(path:pending.path,token:pending.token,prompt:prompt)==nil,
              PasswordBroker.request(path:pending.path,token:pending.token,prompt:"candidate\n"+prompt+"\nwrong")=="ok",
              PasswordBroker.request(path:pending.path,token:pending.token,prompt:prompt)==nil,
              PasswordBroker.request(path:pending.path,token:pending.token,prompt:"candidate\n"+prompt+"\ncorrect")=="ok",
              signal.wait(timeout:.now()+0.05) == .timedOut else{throw HostError.invalid("Password candidate was accepted before authentication.")}
        let callback=Process();callback.executableURL=executable;callback.arguments=["--portlane-password-accepted","--local-command"]
        var callbackEnv=ProcessInfo.processInfo.environment;pending.environment(&callbackEnv,helper:executable.path);callback.environment=callbackEnv
        callback.standardOutput=FileHandle.nullDevice;callback.standardError=FileHandle.standardError
        try callback.run();callback.waitUntilExit()
        guard callback.terminationStatus==0,signal.wait(timeout:.now()+2) == .success,capture.value=="correct" else{throw HostError.invalid("Post-authentication broker callback failed.")}
        // A password entered in the host editor is a candidate only after its
        // exact prompt has been answered, and only the accepted attempt saves.
        let draftSignal=DispatchSemaphore(value:0),draftCapture=AcceptedPasswordTestCapture()
        let draft=try PasswordBroker(password:sample,expected:prompt,saveInitial:true,onAuthenticated:{value in draftCapture.value=value;draftSignal.signal()})
        defer{draft.stop()}
        guard PasswordBroker.request(path:draft.path,token:draft.token,prompt:prompt)==sample,
              draftSignal.wait(timeout:.now()+0.05) == .timedOut,
              PasswordBroker.request(path:draft.path,token:draft.token,prompt:"authenticated")=="ok",
              draftSignal.wait(timeout:.now()+2) == .success,draftCapture.value==sample else {throw HostError.invalid("Staged host password authentication failed.")}
        let retrySignal=DispatchSemaphore(value:0),retryCapture=AcceptedPasswordTestCapture()
        let retry=try PasswordBroker(password:sample,expected:prompt,saveInitial:true,onAuthenticated:{value in retryCapture.value=value;retrySignal.signal()})
        defer{retry.stop()}
        guard PasswordBroker.request(path:retry.path,token:retry.token,prompt:prompt)==sample,
              PasswordBroker.request(path:retry.path,token:retry.token,prompt:prompt)==nil,
              PasswordBroker.request(path:retry.path,token:retry.token,prompt:"candidate\n"+prompt+"\nreplacement")=="ok",
              PasswordBroker.request(path:retry.path,token:retry.token,prompt:"authenticated")=="ok",
              retrySignal.wait(timeout:.now()+2) == .success,retryCapture.value=="replacement" else {throw HostError.invalid("Rejected staged password was not replaced correctly.")}
        let host=PortlaneCore.Host(name:"Vault Test",address:"127.0.0.1",username:"test",authentication:.password)
        let (code,config)=try HostKeyVerification.capture("/usr/bin/ssh",["-G"]+pending.arguments(try host.arguments(savedPassword:true),helper:executable.path))
        guard code==0,config.contains("preferredauthentications password"),config.contains("localcommand "),config.contains("kbdinteractiveauthentication no") || config.contains("kbdinteractiveauthentication false") else {throw HostError.invalid("OpenSSH did not resolve isolated password authentication.")}
        print("Password helper self-test passed (one-use delivery and authenticated-candidate callback).")
    }
    static func authenticated() -> Int32 {
        let env=ProcessInfo.processInfo.environment
        guard env["PORTLANE_ASKPASS_VAULT"]=="1",let path=env["PORTLANE_ASKPASS_SOCKET"],let token=env["PORTLANE_ASKPASS_TOKEN"] else{return 1}
        return PasswordBroker.request(path:path,token:token,prompt:"authenticated")=="ok" ? 0:1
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
        let eligible = hint != "confirm" && hint != "none" && env["PORTLANE_ASKPASS_VAULT"] == "1" && trimmed == env["PORTLANE_ASKPASS_EXPECTED"] && AuthenticationPrompt(prompt:prompt,hint:hint) == .password
        var remember=false
        if !eligible, env["PORTLANE_ASKPASS_VAULT"]=="1", let path=env["PORTLANE_ASKPASS_SOCKET"],let token=env["PORTLANE_ASKPASS_TOKEN"] {
            _ = PasswordBroker.request(path:path,token:token,prompt:"invalidate")
        }
        guard let reply = WorkspacePromptBridge.request(.init(kind:"authentication", prompt:prompt, hint:hint, offerSave:eligible, parent:getppid())), let response=reply.response else { return 1 }
        remember=reply.remember
        if eligible, remember, !response.isEmpty, response.utf8.count<=4096,AuthenticationPrompt.validResponse(response),let path=env["PORTLANE_ASKPASS_SOCKET"],let token=env["PORTLANE_ASKPASS_TOKEN"] {
            _ = PasswordBroker.request(path:path,token:token,prompt:"candidate\n"+trimmed+"\n"+response)
        }
        // Informational prompts acknowledge by exit status alone. Other prompts
        // return exactly one response line; the helper never logs the response.
        if hint != "none" {
            guard AuthenticationPrompt.validResponse(response) else { return 1 }
            FileHandle.standardOutput.write(Data((response+"\n").utf8))
        }
        return 0
    }
}
