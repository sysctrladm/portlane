import SwiftUI
import AppKit
import SwiftTerm
import PortlaneCore
import Combine
import Darwin

// Owned by the session, not by a visible footer. Only the footer observes samples.
final class SessionMetrics: ObservableObject {
    @Published private(set) var statistics = RemoteStatistics()
    private var task: Task<Void, Never>?
    private var socket: RemoteMonitorSocket?
    var sessionID: UUID?
    private var health = DiagnosticSampleHealth()
    func update(_ next: RemoteMonitorSocket?) {
        guard socket !== next else { return }
        stop()
        guard let next else { return }
        socket = next
        health = DiagnosticSampleHealth()
        Diagnostics.shared.record(.monitorStarted,.debug,sessionID: sessionID)
        task = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                let start = ProcessInfo.processInfo.systemUptime
                let sample = await next.sample()
                guard !Task.isCancelled, self?.socket === next else { return }
                do {
                guard let self else { return }
                let duration = Int((ProcessInfo.processInfo.systemUptime-start)*1000)
                let available = sample != RemoteStatistics()
                let previous = self.health.failures
                if let event = self.health.observe(available: available) {
                    Diagnostics.shared.record(event, event == .monitorStale ? .error : event == .monitorRecovered ? .info : .warning, sessionID: self.sessionID, durationMS: duration, attempt: event == .monitorRecovered ? previous : self.health.failures)
                }
                self.statistics = sample
                }
                let delay = max(0.1, RemoteStatistics.refreshInterval - (ProcessInfo.processInfo.systemUptime-start))
                do { try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) } catch { return }
            }
        }
    }
    func stop() { if socket != nil { Diagnostics.shared.record(.monitorStopped,.debug,sessionID:sessionID) }; task?.cancel(); task=nil; socket=nil; statistics = RemoteStatistics() }
    deinit { task?.cancel() }
}

final class ComposerDraft: ObservableObject { @Published var text = "" }

final class Session: NSObject, ObservableObject, Identifiable, LocalProcessTerminalViewDelegate {
    let id: UUID
    let host: PortlaneCore.Host?
    let isSFTP: Bool
    let metrics = SessionMetrics()
    let reconnecting: Bool
    var savedProfile = false
    var isSerial: Bool { host?.serial != nil }
    @Published private(set) var serialReady = false
    @Published private(set) var connectionDuration = ConnectionDuration()
    private var sshReadyDirectory: String?
    private var sshMonitorSocket: RemoteMonitorSocket?
    var monitorSocket: RemoteMonitorSocket? { files?.monitorSocket ?? sshMonitorSocket }
    private var sshReadyTimer: Timer?
    var footerPhase: SessionPhase {
        if host != nil, !isSFTP, !isSerial, phase == .running {
            if connectionDuration.startedAt != nil { return .connected }
            return sshReadyDirectory == nil ? .running : .opening
        }
        return phase
    }
    var footerDuration: ConnectionDuration { files?.connectionDuration ?? connectionDuration }
    var footerIdentity: String {
        guard let host else { return "Local Terminal" }
        if isSerial { return host.name }
        return host.username.isEmpty ? host.address : "\(host.username)@\(host.address)"
    }
    private func cleanSSHMarker() {
        sshReadyTimer?.invalidate(); sshReadyTimer = nil
        if let directory = sshReadyDirectory { try? FileManager.default.removeItem(atPath: directory) }
        sshReadyDirectory = nil
    }
    // The marker is created by an explicit, fixed OpenSSH LocalCommand after
    // authentication, not by recognizing potentially spoofed terminal output.
    private func observeSSHAuthentication(_ arguments: [String]) -> [String] {
        var template = Array("/tmp/portlane-ready.XXXXXXXX".utf8CString)
        guard let directory = template.withUnsafeMutableBufferPointer({ buffer -> String? in
            guard let base = buffer.baseAddress, let result = mkdtemp(base) else { return nil }
            return String(cString: result)
        }) else { return arguments }
        let marker = directory + "/ready"
        guard let configured = SSHConnectionMarker.arguments(arguments, markerPath: marker) else {
            try? FileManager.default.removeItem(atPath: directory)
            return arguments
        }
        sshReadyDirectory = directory
        let timer = Timer(timeInterval: 0.15, repeats: true) { [weak self] timer in
            guard let self, !self.ended else { timer.invalidate(); return }
            if FileManager.default.fileExists(atPath: marker) {
                self.connectionDuration.markConnected(at: ProcessInfo.processInfo.systemUptime)
                self.cleanSSHMarker()
                Diagnostics.shared.record(.sshAuthenticated,sessionID:self.id,durationMS:self.diagnosticElapsed)
                self.metrics.sessionID=self.id
                self.metrics.update(self.sshMonitorSocket)
            }
        }
        sshReadyTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        return configured
    }
    private var serialDirectory: String?
    private var serialTimer: Timer?
    private var serialTerminationPending=false
    var onSerialTerminated: ((UUID)->Void)?
    var serialStopping:Bool { serialTerminationPending }
    private func cleanSerial() { serialTimer?.invalidate();serialTimer=nil; if let path=serialDirectory {try? FileManager.default.removeItem(atPath:path)};serialDirectory=nil;serialReady=false }
    func sendBreak() {
        guard LocalVault.shared.unlocked, serialReady, !ended, let path=serialDirectory else {return}
        do {try Data().write(to:URL(fileURLWithPath:path+"/break"),options:.atomic);record(.serialBreakRequested)}
        catch {record(.serialStartFailed,.error)}
    }
    private func startSerial(_ profile:SerialProfile, env:[String:String]) throws {
        var template=Array("/tmp/portlane-serial.XXXXXXXX".utf8CString)
        guard let directory=template.withUnsafeMutableBufferPointer({ p -> String? in
            guard let base=p.baseAddress,let result=mkdtemp(base) else{return nil};return String(cString:result)
        }),let helper=Bundle.main.executableURL?.path else {throw HostError.invalid("Unable to create serial session.")}
        serialDirectory=directory
        let args=try profile.arguments(breakPath:directory+"/break")
        processLaunched = true;terminal.startProcess(executable:helper,args:args,environment:env.map{"\($0.key)=\($0.value)"},currentDirectory:NSHomeDirectory())
        record(.serialStarted)
        serialTimer=Timer.scheduledTimer(withTimeInterval:0.15,repeats:true){[weak self] timer in
            guard let self else {timer.invalidate();return}
            if self.ended {timer.invalidate();return}
            if FileManager.default.fileExists(atPath:directory+"/ready") {self.connectionDuration.markConnected(at:ProcessInfo.processInfo.systemUptime);self.serialReady=true;timer.invalidate();self.serialTimer=nil;Diagnostics.shared.record(.serialConnected,sessionID:self.id,durationMS:self.diagnosticElapsed)}
        }
    }
    private var diagnosticStart: TimeInterval?
    private var diagnosticElapsed: Int? {diagnosticStart.map {Int((ProcessInfo.processInfo.systemUptime-$0)*1000)}}
    private let allowSavedPassword: Bool
    private let initialLocalDirectory: String
    private var reportedLocalDirectory: String?
    private var broker: PasswordBroker?
    @Published var startupError: String?
    private(set) var terminalIfLoaded: LocalProcessTerminalView?
    var terminal: LocalProcessTerminalView {
        precondition(!isSFTP, "SFTP sessions do not own terminals")
        if let terminalIfLoaded { return terminalIfLoaded }
        let view = SecureTerminalView(frame: CGRect(x:0,y:0,width:800,height:500))
        view.processDelegate = self
        view.getTerminal().changeHistorySize(historyLimit)
        terminalIfLoaded = view
        appearance()
        return view
    }
    private let historyLimit: Int
    private var fileSummary: FileSessionSummary?
    private var fileUpdatePending = false
    var phase: SessionPhase {
        if let files { return files.summary.phase }
        return .terminal(started:started,launched:processLaunched,ended:ended,serial:isSerial,ready:serialReady,failed:startupError != nil || (ended && (exitCode ?? 0) != 0))
    }
    private func record(_ event: DiagnosticEvent, _ level: LogLevel = .info, code: Int? = nil) {
        Diagnostics.shared.record(event,level,code:code,sessionID:id)
    }
    let files: FileWorkspace?
    private var fileObserver: AnyCancellable?
    @Published var ended = false
    @Published var exitCode: Int32?
    @Published private(set) var started = false
    @Published private(set) var processLaunched = false
    @Published private(set) var cancelled = false
    let draftStore = ComposerDraft()
    var composerDraft: String { get { draftStore.text } set { draftStore.text = newValue } }
    var composerReady: Bool { canSend && (host == nil || isSerial || connectionDuration.startedAt != nil) }
    var canSend: Bool { !isSFTP && processLaunched && !ended && (!isSerial || serialReady) }
    var title: String { (isSFTP ? "SFTP — " : "") + (host?.name ?? "Local Terminal") + (isSerial ? " — Serial" : "") }
    init(host: PortlaneCore.Host? = nil, sftp: Bool = false, allowSavedPassword: Bool = true, fileBrowserPreferences:FileBrowserPreferences?=nil, reconnecting:Bool=false, localDirectory:String?=nil) {
        initialLocalDirectory = localDirectory ?? NSHomeDirectory()
        let sessionID=UUID(); self.id=sessionID
        self.allowSavedPassword = allowSavedPassword
        self.host = host; self.isSFTP = sftp; self.reconnecting = reconnecting
        historyLimit = ScrollbackPreference.read()
        files = sftp ? host.map { FileWorkspace(host:$0,sessionID:sessionID,browserPreferences:fileBrowserPreferences,reconnecting:reconnecting) } : nil
        super.init()
        fileSummary = files?.summary
        fileObserver = files?.objectWillChange.sink { [weak self] _ in
            guard let self, !self.fileUpdatePending else { return }
            self.fileUpdatePending=true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }; self.fileUpdatePending=false
                self.metrics.sessionID=self.id
                self.metrics.update(self.files?.connected == true ? self.files?.monitorSocket : nil)
                let next=self.files?.summary
                guard next != self.fileSummary else { return }
                self.fileSummary=next; self.objectWillChange.send()
            }
        }
    }
    func appearance() {
        guard let terminal=terminalIfLoaded else { return }
        AppAppearance.apply(to:terminal,host:host)
        terminal.superview?.layer?.backgroundColor = terminal.nativeBackgroundColor.cgColor
        terminal.superview?.needsLayout = true
    }
    func start() {
        guard LocalVault.shared.unlocked else {return}
        guard !isSFTP, !started, !ended else { return }; started = true; diagnosticStart=ProcessInfo.processInfo.systemUptime
        var env = ProcessInfo.processInfo.environment
        env["TERM"] = "xterm-256color"
        env["COLORTERM"] = "truecolor"
        env["LANG"] = env["LANG"] ?? "en_US.UTF-8"
        // Never inherit a stale helper session into another terminal.
        for key in Array(env.keys) where key.hasPrefix("PORTLANE_ASKPASS") || key == "PORTLANE_DIAGNOSTIC_SESSION" { env.removeValue(forKey:key) }
        if let profile=host?.serial {
            do {try startSerial(profile,env:env)} catch {cleanSerial();startupError=error.localizedDescription;ended=true;record(.serialStartFailed,.error)}
        } else if let host {
            record(.sshOpening)
            DispatchQueue.global(qos:.userInitiated).async { [weak self] in
                let standard=Credentials.standardDirectTrust(host)
                DispatchQueue.main.async { [weak self] in
                    guard let self,!self.ended else{return}
                    self.startSSH(host,env:env,standard:standard)
                }
            }
        } else {
            record(.localStarted,.debug)
            let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
            processLaunched = true;terminal.startProcess(executable:FileManager.default.isExecutableFile(atPath:shell) ? shell : "/bin/zsh",args:["-l"],environment:env.map { "\($0.key)=\($0.value)" },currentDirectory:Self.validLocalDirectory(initialLocalDirectory) ?? NSHomeDirectory())
        }
    }
    @MainActor private func startSSH(_ host:PortlaneCore.Host,env initial:[String:String],standard:Bool) {
        var env=initial
            do {
                guard LocalVault.shared.unlocked else {throw VaultUnlockError.cancelled}
                env.removeValue(forKey:"SSH_ASKPASS_PROMPT")
                guard let helper = Bundle.main.executableURL?.path else { throw HostError.invalid("Missing SSH authentication helper.") }
                env["SSH_ASKPASS"] = helper; env["SSH_ASKPASS_REQUIRE"] = "force"; env["PORTLANE_ASKPASS"] = "1"; env["PORTLANE_DIAGNOSTIC_SESSION"] = id.uuidString
                try WorkspacePromptBridge.environment(&env)
                if let newBroker=try Credentials.broker(for:host,useSaved:allowSavedPassword,standardTrust:standard,sessionID:id) {
                    guard !ended else {newBroker.stop();return}
                    newBroker.environment(&env,helper:helper);broker=newBroker
                }
                guard !ended else {return}
                let defaults=UserDefaults.standard
                try SSHKeyFiles.validateSelection(host, defaultKeyFile: SSHKeyFiles.configuredDefault(defaults))
                let args = try host.arguments(savedPassword:broker != nil,
                    allowAgentForwarding:defaults.bool(forKey:"allowAgentForwarding"),
                    allowX11Forwarding:defaults.bool(forKey:"allowX11Forwarding"),
                    allowConfiguredForwarding:defaults.bool(forKey:"allowConfiguredForwarding"), defaultKeyFile: SSHKeyFiles.configuredDefault(defaults))
                let base=broker?.arguments(args,helper:helper) ?? args
                let environment=env.map { "\($0.key)=\($0.value)" }
                let credentialEpoch=broker == nil ? nil : LocalVault.shared.epoch
                let credentialRevision=Credentials.revision(for:host)
                DispatchQueue.global(qos:.userInitiated).async { [weak self] in
                    let configured=HostKeyVerification.arguments(base,helper:helper,host:host)
                    let trustStillStandard=credentialEpoch == nil || Credentials.standardDirectTrust(host)
                    DispatchQueue.main.async { [weak self] in
                        guard let self,!self.ended else{return}
                        guard LocalVault.shared.unlocked else {self.broker?.stop();self.broker=nil;self.cancelled=true;self.ended=true;return}
                        if let credentialEpoch, (credentialEpoch != LocalVault.shared.epoch || !Credentials.isCurrent(host,revision:credentialRevision)) {
                            self.broker?.stop();self.broker=nil;self.cancelled=true;self.ended=true;return
                        }
                        // Never launch an isolated password transport without its verified trust hook.
                        if credentialEpoch != nil && (!trustStillStandard || !configured.contains(where:{$0.hasPrefix("KnownHostsCommand=")})) {
                            self.broker?.stop();self.broker=nil;self.startupError="SSH trust configuration changed. Reconnect and retry.";self.ended=true;self.record(.sshStartFailed,.error);return
                        }
                        let observed = self.observeSSHAuthentication(configured)
                        self.sshMonitorSocket = RemoteMonitorSocket()
                        let monitored = self.sshMonitorSocket?.masterArguments(observed) ?? observed
                        self.record(.sshStarted);self.processLaunched=true;self.terminal.startProcess(executable:"/usr/bin/ssh",args:monitored,environment:environment,currentDirectory:NSHomeDirectory())
                    }
                }
            } catch {
                broker?.stop(); broker = nil
                if (error as? VaultUnlockError) == .cancelled {cancelled=true} else {startupError = error.localizedDescription;record(.sshStartFailed,.error)}; ended = true
            }
    }
    func stop() { metrics.stop(); sshMonitorSocket?.close(); sshMonitorSocket=nil; cleanSSHMarker(); connectionDuration.reset(); files?.stop(); broker?.stop(); broker = nil; if processLaunched && !ended { if isSerial {serialTerminationPending = true}; terminalIfLoaded?.terminate() }; ended = true; if !serialTerminationPending {cleanSerial()} else {serialTimer?.invalidate();serialTimer=nil;serialReady=false} }
    func stage(_ text: String) { guard LocalVault.shared.unlocked,canSend else { return }; terminal.send(source: terminal, data:Array(text.utf8)[...]) }
    private var lastResizeLog: TimeInterval = -.infinity
    func sizeChanged(source: LocalProcessTerminalView,newCols:Int,newRows:Int) { let now=ProcessInfo.processInfo.systemUptime;guard now-lastResizeLog >= 0.25 else{return};lastResizeLog=now;record(.terminalResized,.trace) }
    func setTerminalTitle(source: LocalProcessTerminalView,title:String) {}
    private static func validLocalDirectory(_ path: String) -> String? {
        var isDirectory: ObjCBool = false
        guard path.hasPrefix("/"), FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else { return nil }
        return path
    }
    var duplicationLocalDirectory: String { reportedLocalDirectory ?? initialLocalDirectory }
    func hostCurrentDirectoryUpdate(source: TerminalView,directory:String?) {
        guard host == nil, !isSFTP else { return }
        let path: String?
        if let directory, let url = URL(string: directory), url.isFileURL,
           url.host == nil || url.host == "" || url.host == "localhost" || url.host == ProcessInfo.processInfo.hostName { path = url.path }
        else { path = directory }
        reportedLocalDirectory = path.flatMap(Self.validLocalDirectory)
    }
    func processTerminated(source: TerminalView,exitCode:Int32?) { DispatchQueue.main.async { [weak self] in self?.metrics.stop(); self?.sshMonitorSocket?.close(); self?.sshMonitorSocket=nil; self?.cleanSSHMarker(); self?.connectionDuration.reset(); self?.broker?.stop(); self?.broker = nil; self?.exitCode = TrustedHosts.exitStatus(exitCode); self?.ended = true; self?.serialTerminationPending=false; self?.cleanSerial(); if let self {self.onSerialTerminated?(self.id);self.onSerialTerminated=nil}
        if let self { let event:DiagnosticEvent = self.isSerial ? .serialExited : self.host == nil ? .localExited : .sshExited; self.record(event,self.exitCode == 0 ? .info : .error,code:self.exitCode.map(Int.init)) } } }
}
struct Pane: Identifiable { var id = UUID(); var sessions: [Session] = []; var selected: UUID?; var tabRevealRevision = UUID() }
struct Snippet: Codable, Identifiable, Equatable { var id = UUID(); var name: String; var text: String }
final class AppState: ObservableObject {
    @Published var workspace = Workspace() {didSet {Credentials.synchronize(workspace)}}
    @Published var snippets: [Snippet] = []
    @Published var panes = [Pane()]
    @Published var activePane: UUID?
    @Published private(set) var pendingCloseRequest: WorkspaceCloseRequest?
    @Published var vertical = false
    @Published var error: String?
    @Published var search = ""
    @Published var quickConnect = false
    @Published var selectedHost: UUID? { didSet { if selectedHost != nil { selectedFolder = nil } } }
    @Published var selectedFolder: String?
    func selectFolder(_ path: String) { selectedHost = nil; selectedFolder = path }
    var newHost: PortlaneCore.Host {
        let paths = FolderPaths.all(workspace.folders + workspace.hosts.map(\.folder))
        return PortlaneCore.Host(folder: selectedFolder.flatMap { paths.contains($0) ? $0 : nil } ?? "")
    }
    @Published var sortMode = UserDefaults.standard.string(forKey:"workspaceSort") ?? "Name (A–Z)" { didSet { UserDefaults.standard.set(sortMode,forKey:"workspaceSort") } }
    @Published var hostAddedOrder = UserDefaults.standard.stringArray(forKey:"hostAddedOrder") ?? []
    @Published var folderAddedOrder = UserDefaults.standard.stringArray(forKey:"folderAddedOrder") ?? []
    @Published var lastOpened = UserDefaults.standard.dictionary(forKey:"lastOpened") as? [String:Double] ?? [:]
    private var observers:[UUID:AnyCancellable]=[:]
    private var retiringSerial:[UUID:Session]=[:]
    private var pendingSessionUpdates=Set<UUID>()
    private func stopSession(_ session:Session) {
        session.stop()
        if session.serialStopping {
            retiringSerial[session.id]=session
            session.onSerialTerminated = { [weak self] id in _ = self?.retiringSerial.removeValue(forKey:id) }
        }
    }
    private func serialInUse(_ device:String, excluding:UUID?=nil)->Bool {
        (panes.flatMap(\.sessions)+Array(retiringSerial.values)).contains { $0.id != excluding && $0.host?.serial?.device == device && (!$0.ended || $0.serialStopping) }
    }
    @Published var editing: PortlaneCore.Host? { didSet { if editing?.id != duplicateDraftID { duplicateSource = nil; duplicateDraftID = nil } } }
    var duplicateSource: PortlaneCore.Host?
    var duplicateDraftID: UUID?
    func duplicateHost(_ source: PortlaneCore.Host) {
        var draft = source; draft.id = UUID(); draft.name += " Copy"
        duplicateSource = source; duplicateDraftID = draft.id; editing = draft
    }
    @Published var newFolder = false
    @Published var newSnippet = false
    @Published var composerOpen = false
    private let directory = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Portlane",isDirectory:true)
    private var loadFailed = false
    private var storageLock: StorageLock?
    private var snippetsLoadFailed = false
    init() {
        activePane = panes[0].id
        Diagnostics.shared.prune()
        Diagnostics.shared.record(.applicationStarted)
        do {
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            storageLock = try StorageLock(directory:directory)
            Diagnostics.shared.beginRun()
            let invalidPreferences=ConfigurationReset.invalidPreferenceCount()
            if invalidPreferences > 0 {Diagnostics.shared.record(.settingsValidationFailed,.warning,code:invalidPreferences)}
            try FileManager.default.setAttributes([.posixPermissions:0o700],ofItemAtPath:directory.path)
            let url = directory.appendingPathComponent("hosts.json")
            if FileManager.default.fileExists(atPath:url.path) { workspace = try Transfer.decode(Data(contentsOf:url),format:.json) }; Diagnostics.shared.record(.workspaceLoaded,.debug)
        } catch { Diagnostics.shared.record(.workspaceLoadFailed,.error); loadFailed = true; self.error = "Could not load saved hosts. Original file will not be overwritten. \(error.localizedDescription)" }
        if !loadFailed {Credentials.synchronize(workspace)}
        if !loadFailed {recordAddedOrder(workspace)}
        do { let url = directory.appendingPathComponent("snippets.json"); if FileManager.default.fileExists(atPath:url.path) { snippets = try JSONDecoder().decode([Snippet].self,from:Data(contentsOf:url)) } } catch { Diagnostics.shared.record(.workspaceScriptFailed,.error); snippetsLoadFailed = true; self.error = "Could not load snippets; original file will not be overwritten." }
    }
    var canResetConfiguration: Bool { storageLock != nil }
    /// A snapshot of local workspace invariants only. Never accesses remote servers or exports IDs.
    func diagnosticHealth() -> [String: String] {
        let ids=panes.flatMap { $0.sessions.map(\.id) }
        let valid = !panes.isEmpty && Set(panes.map(\.id)).count == panes.count && Set(ids).count == ids.count && panes.contains(where:{$0.id == activePane}) && panes.allSatisfy { pane in
            if pane.sessions.isEmpty {return pane.selected == nil}
            return pane.sessions.contains {$0.id == pane.selected}
        }
        return ["Application Configuration":storageLock != nil ? "Passed":"Failed", "Workspace Integrity":(!loadFailed && !snippetsLoadFailed && valid) ? "Passed · Local State":"Failed", "Session Lifecycle":valid ? "Passed · Local State Only":"Failed"]
    }
    func resetConfiguration() throws -> URL {
        guard canResetConfiguration else { throw HostError.invalid("Workspace storage is unavailable or locked by another instance.") }
        let backup = try ConfigurationReset.perform(directory: directory)
        Diagnostics.shared.record(.settingsReset)
        refreshConfiguration()
        return backup
    }
    var configurationBackupDirectory: URL { directory }
    func restoreConfiguration(_ snapshot: ConfigurationReset.Snapshot) throws -> URL {
        guard canResetConfiguration else { throw HostError.invalid("Workspace storage is unavailable or locked by another instance.") }
        let backup = try ConfigurationReset.restore(snapshot, directory: directory)
        Diagnostics.shared.record(.settingsRestored)
        refreshConfiguration()
        return backup
    }
    private func refreshConfiguration() {
        let defaults = UserDefaults.standard
        sortMode = defaults.string(forKey: "workspaceSort") ?? "Name (A–Z)"
        composerOpen = false // Keep unsent commands and active sessions.
        IconPreference.removeLegacySelection(defaults: defaults)
        applyAppearance()
        Diagnostics.shared.prune()
        Diagnostics.shared.updateDetectionPolicy()
    }
    func persistChecked(_ new: Workspace) throws {
        guard storageLock != nil, !loadFailed else { throw HostError.invalid("Host storage is unavailable. Back up and repair hosts.json before saving.") }
        let url = directory.appendingPathComponent("hosts.json")
        let encoded = try Transfer.encode(new,format:.json)
        if FileManager.default.fileExists(atPath:url.path) {
            let previous = try Data(contentsOf:url)
            _ = try Transfer.decode(previous,format:.json)
            let backup = directory.appendingPathComponent("hosts.previous.json")
            try PrivateFile.write(previous,to:backup)
        }
        try PrivateFile.write(encoded,to:url)
        workspace = new
        Diagnostics.shared.record(.workspaceSaved,.debug)
        recordAddedOrder(new)
    }
    func persist(_ new: Workspace) { do { try persistChecked(new) } catch { Diagnostics.shared.record(.workspaceSaveFailed,.error);self.error = error.localizedDescription } }
    func save(_ host: PortlaneCore.Host) throws {
        var w = workspace
        if let i = w.hosts.firstIndex(where:{$0.id == host.id}) { w.hosts[i] = host } else { w.hosts.append(host) }
        if !host.folder.isEmpty && !w.folders.contains(host.folder) { w.folders.append(host.folder) }
        try persistChecked(w)
    }
    func delete(_ host: PortlaneCore.Host, deleteCredentials: Bool) {
        do {
            var w = workspace; w.hosts.removeAll{$0.id == host.id}; try persistChecked(w)
            closeSessions(for: [host.id])
            if deleteCredentials && host.serial == nil && !w.hosts.contains(where: { $0.serial == nil && $0.credentialAccount == host.credentialAccount }) {
                do { try Credentials.remove(host) }
                catch { self.error = "Host deleted, but the saved credential could not be removed. Check Vault settings.\n\(error.localizedDescription)" }
            }
        } catch { self.error = error.localizedDescription }
    }
    func addFolder(_ name: String) throws { try persistChecked(FolderPaths.adding(name, to: workspace)) }
    func renameFolder(_ path: String, name: String) throws {
        let updated = try FolderPaths.renaming(path, to: name, in: workspace)
        let destination = (path.split(separator: "/").dropLast().map(String.init) + [try FolderPaths.normalizeNew(name)]).joined(separator: "/")
        let order = folderAddedOrder.map { FolderPaths.renamedPath($0, from: path, to: destination) }
        try persistChecked(updated)
        folderAddedOrder = order
        recordAddedOrder(updated)
        if let selectedFolder { self.selectedFolder = FolderPaths.renamedPath(selectedFolder, from: path, to: destination) }
    }
    func deleteFolder(_ path: String, mode: FolderDeletionMode, deleteCredentials: Bool) {
        do {
            let plan = try FolderDeletionPlan(path: path, mode: mode, from: workspace)
            let failures = try plan.apply(deleteCredentials: deleteCredentials, persist: { try self.persistChecked($0) },
                disconnect: { self.closeSessions(for: $0) },
                removeCredential: { try Credentials.remove($0) })
            if let selectedFolder, selectedFolder == path || selectedFolder.hasPrefix(path + "/") { self.selectedFolder = nil }
            if !failures.isEmpty {
                self.error = "The folder and its contents were deleted, but \(failures.count) saved vault credential(s) could not be removed. Check Vault settings.\n\(failures[0].localizedDescription)"
            }
        } catch {
            Diagnostics.shared.record(.workspaceSaveFailed, .error)
            self.error = error.localizedDescription
        }
    }
    private func closeSessions(for hostIDs: Set<UUID>) {
        // Take a snapshot before close mutates the panes. Match the saved host ID,
        // not its name/address: unrelated profiles can use the same endpoint.
        let affected: [(Session, UUID)] = panes.flatMap { pane -> [(Session, UUID)] in
            pane.sessions.compactMap { session -> (Session, UUID)? in
                guard let id = session.host?.id, hostIDs.contains(id) else { return nil }
                return (session, pane.id)
            }
        }
        for (session, paneID) in affected { removeSession(session.id, in: paneID) }
        if let id = selectedHost, hostIDs.contains(id) { selectedHost = nil }
        for id in hostIDs { lastOpened.removeValue(forKey: id.uuidString) }
        UserDefaults.standard.set(lastOpened, forKey: "lastOpened")
    }
    func saveSnippetsChecked(_ list:[Snippet]) throws {
        guard storageLock != nil, !snippetsLoadFailed else { throw HostError.invalid("Snippet storage is unavailable; restore snippets.json before saving.") }
        let url = directory.appendingPathComponent("snippets.json")
        if FileManager.default.fileExists(atPath:url.path) {
            let old = try Data(contentsOf:url); _ = try JSONDecoder().decode([Snippet].self,from:old)
            let backup = directory.appendingPathComponent("snippets.previous.json")
            try PrivateFile.write(old,to:backup)
        }
        try PrivateFile.write(JSONEncoder().encode(list),to:url)
        snippets = list
    }
    func saveSnippets(_ list:[Snippet]) { do {try saveSnippetsChecked(list)} catch {Diagnostics.shared.record(.workspaceScriptFailed,.error);self.error=error.localizedDescription} }
    var hasWorkspaceBackup:Bool {FileManager.default.fileExists(atPath:directory.appendingPathComponent("hosts.previous.json").path)}
    var hasScriptBackup:Bool {FileManager.default.fileExists(atPath:directory.appendingPathComponent("snippets.previous.json").path)}
    func restorePrevious(scripts:Bool)throws {
        guard storageLock != nil else {throw HostError.invalid("Workspace is locked by another instance.")}
        let stem=scripts ? "snippets" : "hosts"
        let url=directory.appendingPathComponent(stem+".json")
        let data=try Data(contentsOf:directory.appendingPathComponent(stem+".previous.json"))
        let restoredHosts=scripts ? nil : try Transfer.decode(data,format:.json)
        let restoredScripts=scripts ? try JSONDecoder().decode([Snippet].self,from:data) : nil
        if FileManager.default.fileExists(atPath:url.path) {
            let preserved=directory.appendingPathComponent(stem+".before-restore-"+UUID().uuidString+".json")
            try PrivateFile.write(Data(contentsOf:url),to:preserved)
        }
        try PrivateFile.write(data,to:url)
        if let restoredHosts {workspace=restoredHosts;loadFailed=false;recordAddedOrder(restoredHosts)}
        if let restoredScripts {snippets=restoredScripts;snippetsLoadFailed=false}
        Diagnostics.shared.record(.workspaceRestore)
    }
    var selectedSession: Session? { guard let p = panes.first(where:{$0.id == activePane}) else { return nil }; return p.sessions.first{$0.id == p.selected} }
    func open(_ host: PortlaneCore.Host? = nil, sftp: Bool = false, in paneID: UUID? = nil) {
        guard LocalVault.shared.unlocked else {return}
        if let serial=host?.serial, serialInUse(serial.device) {self.error="This serial device is already open in Portlane.";return}
        if sftp && (host == nil || host?.serial != nil) { self.error="SFTP is only available for SSH hosts.";return }
        do { try host?.validate() } catch { self.error = error.localizedDescription; return }
        let i = panes.firstIndex{$0.id == (paneID ?? activePane)} ?? 0
        let session = Session(host:host,sftp:sftp)
        session.savedProfile = host.map { value in workspace.hosts.contains(where:{$0.id==value.id}) } ?? false
        observe(session)
        if let host { lastOpened[host.id.uuidString]=Date().timeIntervalSince1970;UserDefaults.standard.set(lastOpened,forKey:"lastOpened") }
        var updated = panes
        updated[i].sessions.append(session); updated[i].selected = session.id
        panes = updated; activePane = updated[i].id
        Diagnostics.shared.record(.workspaceTabOpened, sessionID: session.id)
    }
    func canDuplicate(_ session: Session, in pane: UUID) -> Bool {
        LocalVault.shared.unlocked && pendingCloseRequest == nil && !session.isSerial &&
            panes.contains { $0.id == pane && $0.sessions.contains { $0 === session } }
    }
    var canDuplicateSelected: Bool {
        guard let session = selectedSession, let pane = activePane else { return false }
        return canDuplicate(session, in: pane)
    }
    func duplicateSelected() {
        guard let session = selectedSession, let pane = activePane else { return }
        duplicate(session, in: pane)
    }
    func duplicate(_ session: Session, in pane: UUID) {
        guard canDuplicate(session, in: pane), let i = panes.firstIndex(where: { $0.id == pane }),
              let j = panes[i].sessions.firstIndex(where: { $0 === session }) else { return }
        let host: PortlaneCore.Host?
        do {
            host = try ReconnectPolicy.resolve(session.host, wasSaved: session.savedProfile, workspace: workspace)
            try host?.validate()
        } catch { self.error = error.localizedDescription; return }
        guard host?.serial == nil, !session.isSFTP || host != nil else { return }
        let copy = Session(host: host, sftp: session.isSFTP,
                           fileBrowserPreferences: session.files?.duplicationPreferences,
                           localDirectory: host == nil ? session.duplicationLocalDirectory : nil)
        copy.savedProfile = session.savedProfile
        observe(copy)
        var updated = panes
        updated[i].sessions.insert(copy, at: j + 1)
        panes = updated
        select(copy, in: pane)
        Diagnostics.shared.record(.workspaceTabOpened, sessionID: copy.id)
    }
    func reconnect(_ session:Session,in pane:UUID) {
        guard LocalVault.shared.unlocked else {return}
        Diagnostics.shared.record(session.isSFTP ? .sftpReconnectRequested : .sshReconnectRequested,sessionID:session.id)
        if let files=session.files {
            guard files.reconnectAvailable else{return}
            if files.previousConnectionClosing {self.error="The previous SFTP connection is closing. Try reconnecting again.";return}
        }
        let currentHost:PortlaneCore.Host?
        do {currentHost=try ReconnectPolicy.resolve(session.host,wasSaved:session.savedProfile,workspace:workspace)}
        catch {self.error=error.localizedDescription;return}
        if let serial=currentHost?.serial, serialInUse(serial.device,excluding:session.id) {self.error="This serial device is already open in Portlane.";return}
        guard let i = panes.firstIndex(where:{$0.id == pane}), let j = panes[i].sessions.firstIndex(where:{$0.id == session.id}) else { return }
        if session.isSerial && session.started && !session.ended {session.stop()}
        if session.serialStopping {self.error="The previous serial session is closing. Reconnect after the port has been released.";return}
        if session.isSFTP && (currentHost == nil || currentHost?.serial != nil) {self.error="This host is now a serial profile. Open it from the host list.";return}
        do {try currentHost?.validate()} catch {self.error=error.localizedDescription;return}
        let replacement = Session(host:currentHost,sftp:session.isSFTP,allowSavedPassword:true,fileBrowserPreferences:session.files?.browserPreferences,reconnecting:true)
        replacement.savedProfile=session.savedProfile
        observers.removeValue(forKey:session.id);observe(replacement)
        var updated = panes; updated[i].sessions[j] = replacement; updated[i].selected = replacement.id
        session.stop(); panes = updated; activePane = pane
    }
    func select(_ session:Session,in pane:UUID) {
        guard LocalVault.shared.unlocked, let i = panes.firstIndex(where:{$0.id == pane}), panes[i].sessions.contains(where: { $0 === session }) else {return}
        let revision = UUID(), epoch = LocalVault.shared.epoch
        // Do not leave keyboard input directed at another pane while switching.
        if let window = NSApp.keyWindow, window.attachedSheet == nil,
           let previous = selectedSession, previous !== session,
           ownsFocus(previous, in: window) { window.makeFirstResponder(nil) }
        var updated = panes
        updated[i].selected = session.id; updated[i].tabRevealRevision = revision
        panes = updated; activePane = pane
        func restoreFocus(_ retries: Int) {
            guard LocalVault.shared.unlocked, LocalVault.shared.epoch == epoch,
                  self.activePane == pane, self.selectedSession === session,
                  self.panes.first(where: { $0.id == pane })?.tabRevealRevision == revision,
                  NSApp.modalWindow == nil, let window = NSApp.keyWindow,
                  window.sheetParent == nil, window.attachedSheet == nil else { return }
            let candidates: [NSView]
            if let files = session.files { candidates = files.focusTables.filter { $0.isEnabled }.map { $0 as NSView } }
            else { candidates = session.terminalIfLoaded.map { [$0 as NSView] } ?? [] }
            if let target = candidates.first(where: { $0.window === window && !$0.isHiddenOrHasHiddenAncestor }) {
                window.makeFirstResponder(target)
            } else if retries > 0, window.firstResponder == nil || window.firstResponder === window {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { restoreFocus(retries - 1) }
            }
        }
        DispatchQueue.main.async { restoreFocus(3) }
    }
    private func ownsFocus(_ session: Session, in window: NSWindow) -> Bool {
        guard let responder = window.firstResponder else { return false }
        if let terminal = session.terminalIfLoaded, terminal === responder { return true }
        return session.files?.focusTables.contains(where: { $0 === responder }) == true
    }
    func navigateTab(number: Int? = nil, forward: Bool = true) {
        guard LocalVault.shared.unlocked, NSApp.modalWindow == nil, let window = NSApp.keyWindow,
              window.sheetParent == nil, window.attachedSheet == nil,
              let pane = panes.first(where: { $0.id == activePane }) else { return }
        let selected = pane.sessions.firstIndex { $0.id == pane.selected }
        let index: Int?
        if let number { index = TabNavigation.index(count: pane.sessions.count, selected: selected, number: number) }
        else { index = TabNavigation.adjacent(count: pane.sessions.count, selected: selected, forward: forward) }
        if let index { select(pane.sessions[index], in: pane.id) }
    }
    var activeTabCount: Int { panes.first(where: { $0.id == activePane })?.sessions.count ?? 0 }
    func clearComposerDrafts() { for session in panes.flatMap(\.sessions) { session.composerDraft = "" } }

    func requestClose(_ session: Session, in pane: UUID) {
        guard pendingCloseRequest == nil,
              panes.contains(where: { $0.id == pane && $0.sessions.contains(where: { $0.id == session.id }) }) else { return }
        handleCloseRequest(WorkspaceCloseRequest(paneID: pane, target: .tab(sessionID: session.id, title: session.title)))
    }
    func canCloseTabs(_ scope: WorkspaceCloseRequest.Scope, around session: Session, in pane: UUID) -> Bool {
        guard LocalVault.shared.unlocked, pendingCloseRequest == nil,
              let current = panes.first(where: { $0.id == pane }) else { return false }
        return !scope.targets(anchor: session.id, orderedIDs: current.sessions.map(\.id)).isEmpty
    }
    func requestCloseTabs(_ scope: WorkspaceCloseRequest.Scope, around session: Session, in pane: UUID) {
        guard canCloseTabs(scope, around: session, in: pane),
              let current = panes.first(where: { $0.id == pane }) else { return }
        let ids = scope.targets(anchor: session.id, orderedIDs: current.sessions.map(\.id))
        handleCloseRequest(WorkspaceCloseRequest(paneID: pane, target: .tabs(anchor: session.id, scope: scope, sessionIDs: ids)))
    }
    func requestClosePane(_ id: UUID) {
        guard pendingCloseRequest == nil, panes.count > 1, let pane = panes.first(where: { $0.id == id }) else { return }
        handleCloseRequest(WorkspaceCloseRequest(paneID: id, target: .pane(sessionIDs: pane.sessions.map(\.id))))
    }
    private func handleCloseRequest(_ request: WorkspaceCloseRequest) {
        if ConfirmationPreferences.confirmsClose() { pendingCloseRequest = request }
        else { executeCloseRequest(request) }
    }
    func cancelCloseRequest() { pendingCloseRequest = nil }
    func confirmCloseRequest(_ request: WorkspaceCloseRequest) {
        // Ignore an old confirmation callback or a target that has been removed/replaced.
        guard pendingCloseRequest == request else { return }
        pendingCloseRequest = nil
        executeCloseRequest(request)
    }
    private func executeCloseRequest(_ request: WorkspaceCloseRequest) {
        guard let i = panes.firstIndex(where: { $0.id == request.paneID }),
              request.matches(paneID: panes[i].id, sessionIDs: panes[i].sessions.map(\.id)) else { return }
        switch request.target {
        case let .tab(id, _):
            removeSession(id, in: request.paneID)
        case let .tabs(anchor, _, ids):
            guard LocalVault.shared.unlocked else { return }
            for id in ids { removeSession(id, in: request.paneID) }
            if let survivor = panes.first(where: { $0.id == request.paneID })?.sessions.first(where: { $0.id == anchor }) {
                select(survivor, in: request.paneID)
            }
        case .pane:
            guard panes.count > 1 else { return }
            var updated = panes
            let closing = updated.remove(at: i)
            for session in closing.sessions { observers.removeValue(forKey: session.id) }
            panes = updated
            Diagnostics.shared.record(.workspacePaneClosed)
            if activePane == closing.id { activePane = updated.first?.id }
            for session in closing.sessions { stopSession(session) }
        }
    }
    // Internal cleanup is already authorized (confirmed close, confirmed host/folder
    // deletion, or cancelled authentication). Never open another confirmation here.
    private func removeSession(_ id: UUID, in paneID: UUID) {
        guard let i = panes.firstIndex(where: { $0.id == paneID }),
              let j = panes[i].sessions.firstIndex(where: { $0.id == id }) else { return }
        var updated = panes
        let selection = WorkspaceCloseRequest.selectionAfterClosing(id, selected: updated[i].selected, orderedIDs: updated[i].sessions.map(\.id))
        let session = updated[i].sessions.remove(at: j)
        updated[i].selected = selection
        observers.removeValue(forKey: id)
        if WorkspaceCloseRequest.shouldRemoveEmptyPane(remainingTabs:updated[i].sessions.count,paneCount:updated.count) {
            updated.remove(at: i)
            if activePane == paneID { activePane = updated.first?.id }
            Diagnostics.shared.record(.workspacePaneClosed)
        }
        panes = updated
        Diagnostics.shared.record(.workspaceTabClosed, sessionID: id)
        stopSession(session)
    }
    func trackFocus(_ window:NSWindow) {
        guard window.isKeyWindow, window.attachedSheet == nil else { return }
        if let pane = panes.first(where: { p in p.sessions.contains(where: { $0.id == p.selected && ownsFocus($0, in: window) }) }), activePane != pane.id { activePane = pane.id }
    }
    func closeSelected() { if let s = selectedSession,let p = activePane { requestClose(s,in:p) } }
    func split(sideBySide:Bool) {
        Diagnostics.shared.record(.workspaceSplit)
        if panes.count == 2 { vertical = sideBySide; return }
        let selectedHost = selectedSession?.host; let host = selectedHost?.serial != nil ? nil : selectedHost; vertical = sideBySide; let p = Pane(); panes.append(p); activePane = p.id; open(host,in:p.id)
    }
    private func recordAddedOrder(_ w:Workspace) {
        let ids=w.hosts.map{$0.id.uuidString};hostAddedOrder=hostAddedOrder.filter{ids.contains($0)};for id in ids where !hostAddedOrder.contains(id){hostAddedOrder.append(id)}
        let paths=w.folders+w.hosts.map(\.folder).filter{!$0.isEmpty};folderAddedOrder=folderAddedOrder.filter{paths.contains($0)};for path in paths where !folderAddedOrder.contains(path){folderAddedOrder.append(path)}
        UserDefaults.standard.set(hostAddedOrder,forKey:"hostAddedOrder");UserDefaults.standard.set(folderAddedOrder,forKey:"folderAddedOrder")
    }
    private func observe(_ session:Session) { observers[session.id]=session.objectWillChange.sink{[weak self,weak session] _ in
        guard let self,let session,self.pendingSessionUpdates.insert(session.id).inserted else{return}
        let id=session.id
        DispatchQueue.main.async { [weak self,weak session] in
            guard let self else{return}
            self.pendingSessionUpdates.remove(id)
            guard let session else{return}
            guard let pane=self.panes.first(where:{$0.sessions.contains(where:{$0.id==session.id})}) else{return}
            if session.cancelled || session.files?.unlockCancelled == true {self.removeSession(session.id, in: pane.id)}
            else {self.objectWillChange.send()}
        }
    } }
    func moveHost(_ id:UUID,to folder:String,before target:UUID?=nil){var w=workspace;guard let i=w.hosts.firstIndex(where:{$0.id==id}),target != id else{return};var h=w.hosts.remove(at:i);h.folder=folder;if !folder.isEmpty && !w.folders.contains(folder){w.folders.append(folder)};let position=target.flatMap{t in w.hosts.firstIndex(where:{$0.id==t})} ?? w.hosts.endIndex;w.hosts.insert(h,at:position);sortMode="Manual";persist(w)}
    func moveFolder(_ folder:String,before target:String){guard folder != target, !target.hasPrefix(folder+"/"), (folder as NSString).deletingLastPathComponent == (target as NSString).deletingLastPathComponent else{return};var w=workspace;for path in [folder,target] where !w.folders.contains(path){w.folders.append(path)};let moved=w.folders.filter{$0==folder || $0.hasPrefix(folder+"/")};w.folders.removeAll{$0==folder || $0.hasPrefix(folder+"/")};let index=w.folders.firstIndex(of:target) ?? w.folders.endIndex;w.folders.insert(contentsOf:moved,at:index);sortMode="Manual";persist(w)}
    func applyAppearance() { panes.flatMap(\.sessions).forEach{$0.appearance()} }
    var exitRisk: WorkspaceExitRisk {
        WorkspaceExitRisk(panes.flatMap(\.sessions).map { session in
            .init(phase: session.phase, busy: session.files?.busy ?? false,
                  transferring: session.files?.transferring ?? false)
        })
    }
    func stopAll() { panes.flatMap(\.sessions).forEach{$0.stop()};Diagnostics.shared.record(.applicationStopped);Diagnostics.shared.endRun() }
}

// Start only after AppKit has installed the container and provided a nonzero viewport.
// Constrain drawing to the viewport so a terminal cannot cover the tab bar or sidebar.
final class TerminalContainer: NSView {
    weak var session: Session?
    private var pendingStart = false
    private var edgeScroller: NSScroller?
    private weak var attachedTerminal: LocalProcessTerminalView?
    private var paddingX = TerminalViewport.defaultHorizontal
    private var paddingY = TerminalViewport.defaultVertical
    private func viewport(for terminal: LocalProcessTerminalView) -> NSRect {
        let available = TerminalViewport.content(in: bounds, horizontal: paddingX, vertical: paddingY)
        // Use SwiftTerm's optimal grid height rather than nominal font size.
        // Calculate before resizing to avoid intermediate PTY resizes.
        let rows = terminal.getTerminal().rows
        guard rows > 0 else { return available }
        let rowHeight = terminal.getOptimalFrameSize().height / CGFloat(rows)
        return TerminalViewport.centeredRows(in: available, rowHeight: rowHeight)
    }
    func setPadding(x: Double, y: Double) { paddingX = x; paddingY = y }
    override var intrinsicContentSize: NSSize { NSSize(width:NSView.noIntrinsicMetric,height:NSView.noIntrinsicMetric) }
    override init(frame: NSRect) {
        super.init(frame:frame); wantsLayer = true; layer?.masksToBounds = true; clipsToBounds = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    func attach(_ session: Session) {
        let term = session.terminal
        if self.session !== session { detach() }
        if let previous = term.superview as? TerminalContainer, previous !== self {
            previous.detach()
        }
        self.session = session
        attachedTerminal = term
        layer?.backgroundColor = term.nativeBackgroundColor.cgColor
        if term.superview !== self {
            term.removeFromSuperview(); term.isHidden = true
            term.autoresizingMask = []
            addSubview(term)
            if session.started { DispatchQueue.main.async { [weak self,weak session] in
                guard LocalVault.shared.unlocked,let self,let session,session.terminal.superview === self else { return }; if let window=self.window,window.attachedSheet == nil,NSApp.modalWindow == nil {window.makeFirstResponder(session.terminal)}
            } }
        }
        needsLayout = true; synchronize()
    }
    // Move the *same* native control, not a second scrollbar with a separate model.
    // SwiftTerm 1.10.1 uses its frame width for column calculations and its target,
    // action and hitPart for scrolling. Preserve those and the original width.
    private func layoutScroller(for term: LocalProcessTerminalView) {
        if edgeScroller == nil, let native = term.subviews.compactMap({ $0 as? NSScroller }).first {
            native.removeFromSuperview()
            native.autoresizingMask = []
            addSubview(native, positioned: .above, relativeTo: term)
            edgeScroller = native
        }
        guard let scroller = edgeScroller else { return }
        let bg = term.nativeBackgroundColor.usingColorSpace(.sRGB)
        let red: CGFloat = bg?.redComponent ?? 0
        let green: CGFloat = bg?.greenComponent ?? 0
        let blue: CGFloat = bg?.blueComponent ?? 0
        let luminance: CGFloat = 0.2126 * red + 0.7152 * green + 0.0722 * blue
        let dark = luminance < 0.5
        let appearanceName: NSAppearance.Name = dark ? .darkAqua : .aqua
        if scroller.appearance?.name != appearanceName {
            scroller.appearance = NSAppearance(named: appearanceName)
        }
        // A standalone overlay NSScroller fades out, with no NSScrollView to
        // manage its visibility. Use the persistent native legacy style instead.
        // Explicit Aqua/Dark Aqua above follows the terminal palette, not the UI.
        // SwiftTerm retains ownership of scroll position, knob size and actions.
        if scroller.scrollerStyle != .legacy {
            scroller.scrollerStyle = .legacy
            scroller.needsDisplay = true
        }
        if scroller.alphaValue != 1 { scroller.alphaValue = 1 }
        if scroller.knobStyle != .default { scroller.knobStyle = .default }
        let width = NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy)
        let frame = TerminalViewport.scrollbar(in: bounds, width: width)
        if scroller.frame != frame { scroller.frame = frame }
        scroller.isHidden = false
    }
    // Restore the upstream hierarchy before a session changes tabs or panes.
    func detach() {
        if let term = attachedTerminal, term.superview === self {
            if let scroller = edgeScroller, scroller.superview === self {
                scroller.removeFromSuperview()
                scroller.scrollerStyle = .legacy
                scroller.knobStyle = .default
                scroller.appearance = nil
                scroller.isHidden = false
                let w = NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy)
                scroller.frame = TerminalViewport.scrollbar(in: term.bounds, width: w)
                scroller.autoresizingMask = [.minXMargin, .height]
                term.addSubview(scroller)
            }
            term.removeFromSuperview()
        } else if let scroller = edgeScroller, scroller.superview === self {
            scroller.removeFromSuperview()
        }
        edgeScroller = nil
        attachedTerminal = nil
        pendingStart = false
        session = nil
    }
    override func layout() { super.layout(); synchronize() }
    override func setFrameSize(_ newSize: NSSize) { super.setFrameSize(newSize); synchronize() }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); synchronize() }
    private func synchronize() {
        guard let session, session.terminal.superview === self, window != nil,
              bounds.width >= 40, bounds.height >= 40 else {
            edgeScroller?.isHidden = true
            return
        }
        let frame = viewport(for: session.terminal)
        if session.terminal.frame != frame { session.terminal.frame = frame }
        layoutScroller(for: session.terminal)
        session.terminal.isHidden = false
        guard !session.started, !session.ended, !pendingStart else { return }
        pendingStart = true
        DispatchQueue.main.async { [weak self, weak session] in
            guard let self, let session, self.session === session else { return }
            self.pendingStart = false
            guard LocalVault.shared.unlocked,session.terminal.superview === self,
                  self.window != nil, self.bounds.width >= 40, self.bounds.height >= 40 else { return }
            let frame = self.viewport(for: session.terminal)
            if session.terminal.frame != frame { session.terminal.frame = frame }
            self.layoutScroller(for: session.terminal)
            session.start(); if let window=self.window,window.attachedSheet == nil,NSApp.modalWindow == nil {window.makeFirstResponder(session.terminal)}
        }
    }
}
struct TerminalSurface: NSViewRepresentable {
    let session: Session
    @AppStorage("terminalPaddingX") private var paddingX = TerminalViewport.defaultHorizontal
    @AppStorage("terminalPaddingY") private var paddingY = TerminalViewport.defaultVertical
    func makeNSView(context: Context) -> TerminalContainer { let view = TerminalContainer(frame:.zero); view.setPadding(x:paddingX,y:paddingY); view.attach(session); return view }
    func updateNSView(_ view:TerminalContainer,context:Context) { view.setPadding(x:paddingX,y:paddingY); view.attach(session) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: TerminalContainer, context: Context) -> CGSize? {
        let width = proposal.width ?? 480; let height = proposal.height ?? 300
        return CGSize(width:width.isFinite ? max(0,width) : 480,height:height.isFinite ? max(0,height) : 300)
    }
    static func dismantleNSView(_ nsView:TerminalContainer,coordinator:()) {
        nsView.detach()
    }
}
