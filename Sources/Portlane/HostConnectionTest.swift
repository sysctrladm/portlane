import Foundation
import Combine
import Darwin
import PortlaneCore

/// UI state is mutated on the main thread. Each probe runs on a worker queue,
/// owns its private socket and process, and discards stale results on cancel.
final class HostConnectionTest: ObservableObject {
    enum Result: Equatable { case idle, testing, success, failed(String) }
    @Published private(set) var result: Result = .idle
    private var job: ProbeJob?
    private var serialTestID: UUID?
    var running: Bool { result == .testing }

    func reset() {
        job?.cancel()
        if running,let job { Diagnostics.shared.record(.sshTestCancelled,.debug,sessionID:job.id) }
        serialTestID=nil
        job = nil
        result = .idle
    }
    func fail(_ detail: String) { reset(); result = .failed(detail) }
    func startSerial(_ profile: SerialProfile) {
        reset(); let id=UUID();serialTestID=id;result = .testing
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            let outcome:Result
            do { try profile.testPort();outcome = .success;Diagnostics.shared.record(.serialPortTestPassed,sessionID:id) }
            catch {outcome = .failed(error.localizedDescription);Diagnostics.shared.record(.serialPortTestFailed,.error,code:(error as NSError).code,sessionID:id)}
            DispatchQueue.main.async { [weak self] in guard let self,self.serialTestID==id else{return};self.serialTestID=nil;self.result=outcome }
        }
    }
    func start(host: PortlaneCore.Host, password: String?, useSaved: Bool) {
        reset()
        let current=ProbeJob();job=current;result = .testing
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            let standard=(useSaved || password != nil) && Credentials.standardDirectTrust(host)
            DispatchQueue.main.async { [weak self] in
                guard let self,self.job === current else{return}
                do {
                    if host.authMode == .automatic && password != nil && !standard { throw HostError.invalid("Automatic saved password entry requires standard direct SSH trust.") }
                    let secret=try password ?? (useSaved && host.passwordPrompt != nil ? Credentials.password(for:host,standardTrust:standard):nil)
                    guard self.job === current else{return}
                    guard let helper=Bundle.main.executableURL?.path else {throw HostError.invalid("Missing SSH authentication helper.")}
                    var promptEnvironment:[String:String]=[:]
                    try WorkspacePromptBridge.environment(&promptEnvironment)
                    Diagnostics.shared.record(.sshTestStarted,sessionID:current.id)
                    DispatchQueue.global(qos:.userInitiated).async { [weak self] in
                        let outcome=current.run(host:host,password:secret,helper:helper,promptEnvironment:promptEnvironment)
                        DispatchQueue.main.async { [weak self] in
                            guard let self,self.job === current else{return}
                            self.job=nil;self.result=outcome
                            if outcome == .success {Diagnostics.shared.record(.sshTestPassed,sessionID:current.id)} else if case .failed = outcome {Diagnostics.shared.record(.sshTestFailed,.error,sessionID:current.id)}
                        }
                    }
                } catch {if self.job === current {self.fail(error.localizedDescription)}}
            }
        }
    }
    deinit { job?.cancel() }
}

private final class ProbeJob {
    let id=UUID()
    private let lock = NSLock()
    private var cancelled = false
    func cancel() { lock.lock(); cancelled = true; lock.unlock() }
    private var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }

    func run(host: PortlaneCore.Host, password: String?, helper: String, promptEnvironment:[String:String]) -> HostConnectionTest.Result {
        var template = Array("/tmp/portlane-test.XXXXXXXX".utf8CString)
        guard let directory = template.withUnsafeMutableBufferPointer({ p -> String? in
            guard let base = p.baseAddress, let path = mkdtemp(base) else { return nil }
            return String(cString: path)
        }) else { return .failed("Unable to create a private SSH test directory.") }
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let path = directory + "/control"
        var broker: PasswordBroker?
        defer { broker?.stop() }
        let process = Process()
        defer {
            if process.isRunning {
                process.terminate()
                let limit = ProcessInfo.processInfo.systemUptime + 1
                while process.isRunning && ProcessInfo.processInfo.systemUptime < limit { Thread.sleep(forTimeInterval: 0.025) }
                if process.isRunning { _ = Darwin.kill(process.processIdentifier, SIGKILL) }
                process.waitUntilExit()
            }
        }
        do {
            var env = ProcessInfo.processInfo.environment
            for key in Array(env.keys) where key.hasPrefix("PORTLANE_ASKPASS") { env.removeValue(forKey: key) }
            env.removeValue(forKey: "SSH_ASKPASS_PROMPT")
            env["SSH_ASKPASS"] = helper
            env["SSH_ASKPASS_REQUIRE"] = "force"
            env["PORTLANE_ASKPASS"] = "1"
            env["PORTLANE_ASKPASS_CONNECTION_TEST"] = "1"
            env.merge(promptEnvironment){_,new in new}
            env["PORTLANE_DIAGNOSTIC_SESSION"] = id.uuidString
            if let password, !password.isEmpty {
                guard let expected = host.passwordPrompt else {
                    throw HostError.invalid("Automatic password entry requires a direct connection and username. Clear the password to enter it interactively.")
                }
                let value = try PasswordBroker(password: password, expected: expected)
                value.environment(&env, helper: helper)
                broker = value
            }
            process.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
            let defaultKeyFile = SSHKeyFiles.configuredDefault()
            try SSHKeyFiles.validateSelection(host, defaultKeyFile: defaultKeyFile)
            process.arguments = HostKeyVerification.arguments(try ConnectionProbe.arguments(for: host, socketPath: path, savedPassword: broker != nil, defaultKeyFile: defaultKeyFile),helper:helper,host:host)
            process.environment = env
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            if isCancelled { return .idle }
            try process.run()
            let deadline = ProcessInfo.processInfo.systemUptime + 90
            while !isCancelled && ProcessInfo.processInfo.systemUptime < deadline {
                if !process.isRunning {
                    return .failed("SSH exited before authentication was confirmed (exit \(process.terminationStatus)). Check the address, credentials and server fingerprint.")
                }
                var info = stat()
                // The path is unique to this process and inside a 0700 directory.
                if lstat(path, &info) == 0 && (info.st_mode & mode_t(S_IFMT)) == mode_t(S_IFSOCK) {
                    return .success
                }
                Thread.sleep(forTimeInterval: 0.1)
            }
            return isCancelled ? .idle : .failed("Connection test timed out after 90 seconds.")
        } catch { return .failed(error.localizedDescription) }
    }
}
