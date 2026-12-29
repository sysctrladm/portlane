import SwiftUI
import AppKit
import UniformTypeIdentifiers
import Darwin
import PortlaneCore
import os

extension Notification.Name {
    static let portlaneUpload = Notification.Name("\(ApplicationIdentity.bundleIdentifier).sftp.upload")
    static let portlaneDownload = Notification.Name("\(ApplicationIdentity.bundleIdentifier).sftp.download")
}

private final class TransferCancellation {
    private let lock=NSLock(); private var value=false
    func cancel(){lock.lock();value=true;lock.unlock()}
    var cancelled:Bool {lock.lock();defer{lock.unlock()};return value}
}
private enum ConflictChoice: Equatable {case overwrite, keepBoth, skip, cancel}
private final class TransferConflict: Identifiable {
    let id=UUID(), existing:SFTPEntry, incoming:SFTPEntry, canOverwrite:Bool, multiple:Bool
    private let lock=NSLock()
    private var answer:(ConflictChoice,Bool)?
    init(existing:SFTPEntry,incoming:SFTPEntry,canOverwrite:Bool,multiple:Bool){self.existing=existing;self.incoming=incoming;self.canOverwrite=canOverwrite;self.multiple=multiple}
    func resolve(_ choice:ConflictChoice,_ all:Bool=false){lock.lock();defer{lock.unlock()};if answer==nil{answer=(choice,all)}}
    func wait(_ token:TransferCancellation)->(ConflictChoice,Bool){
        while !token.cancelled {lock.lock();let result=answer;lock.unlock();if let result{return result};Thread.sleep(forTimeInterval:0.05)}
        return (.cancel,false)
    }
}
struct FileRow: Identifiable, Equatable {
    var name:String; var size:UInt64?; var directory:Bool; var regular:Bool; var symlink:Bool; var modified:Date?; var mode:UInt32?
    var id:String{name}
    var symbol:InterfaceGlyph{directory ? .folder : symlink ? .external : .file}
    var permissionText:String { mode.map{String(format:"%04o",$0 & 0xFFF)} ?? "—" }
    var sizeText:String { directory ? "—" : size.map{ByteCountFormatter.string(fromByteCount:Int64(clamping:$0),countStyle:.file)} ?? "—" }
}
struct FileBrowserPreferences {
    let localPath: String
    let visibility: SFTPFileVisibility
    var remotePath: String? = nil
}
final class FileWorkspace: ObservableObject {
    let reconnecting:Bool
    let host:PortlaneCore.Host; let id=UUID(); let sessionID:UUID
    weak var localFocusTable: FileTableView?
    weak var remoteFocusTable: FileTableView?
    var prefersRemoteFocus = false
    var focusTables: [FileTableView] {
        (prefersRemoteFocus ? [remoteFocusTable, localFocusTable] : [localFocusTable, remoteFocusTable]).compactMap { $0 }
    }
    private func record(_ event:DiagnosticEvent,_ level:LogLevel = .info,code:Int?=nil){Diagnostics.shared.record(event,level,code:code,sessionID:sessionID)}
    @Published private(set) var localLoading=false
    private let localQueue=DispatchQueue(label:"\(ApplicationIdentity.bundleIdentifier).sftp.local",qos:.userInitiated)
    private var localRequest=LatestRequest()
    var summary:FileSessionSummary { .init(phase:lifecycle.phase,busy:busy,localLoading:localLoading,hasLocalSelection:!localSelection.isEmpty,hasRemoteSelection:!remoteSelection.isEmpty,visibility:visibility,cancelled:unlockCancelled) }
    @Published var localPath=NSHomeDirectory(); @Published var remotePath="."
    @Published var local:[FileRow]=[]; @Published var remote:[FileRow]=[]
    @Published var localSelection=Set<String>(); @Published var remoteSelection=Set<String>()
    // Browser-only, session-local visibility. New SFTP tabs hide dotfiles.
    @Published var visibility = SFTPFileVisibility() {
        didSet {
            if oldValue.local != visibility.local && !visibility.local {
                localSelection = localSelection.filter { visibility.permits($0, remote: false) }
            }
            if oldValue.remote != visibility.remote && !visibility.remote {
                remoteSelection = remoteSelection.filter { visibility.permits($0, remote: true) }
            }
        }
    }
    @Published var unlockCancelled=false
    @Published private(set) var lifecycle = SFTPConnectionLifecycle()
    @Published private(set) var connectionDuration = ConnectionDuration()
    var connected: Bool { lifecycle.connected }
    var reconnectAvailable: Bool { lifecycle.reconnectAvailable }
    var previousConnectionClosing: Bool { retiringProcess != nil || workerDraining }
    @Published private var workerDraining=false
    var browserPreferences: FileBrowserPreferences { .init(localPath:localPath,visibility:visibility) }
    var duplicationPreferences: FileBrowserPreferences { .init(localPath:localPath,visibility:visibility,remotePath:connected ? remotePath : nil) }
    private let initialRemotePath: String?
    @Published fileprivate var conflict:TransferConflict?
    @Published private(set) var busy=false
    @Published private(set) var status="Connecting…"
    @Published private(set) var connectionFailure:String?
    @Published private(set) var transferNotice:SFTPTransientNotice?
    private var noticeTimer:Timer?
    private(set) var monitorSocket:RemoteMonitorSocket?
    @Published var failure:String?
    @Published var transferDirection=""
    @Published var transferring=false; @Published var progress:Double=0; @Published var transferText=""; @Published var bytesPerSecond:Double=0
    private let queue=DispatchQueue(label:"\(ApplicationIdentity.bundleIdentifier).sftp",qos:.userInitiated)
    private var cancellation=TransferCancellation()
    @Published private var retiringProcess:Process?; private var process:Process?; private var broker:PasswordBroker?; private var client:SFTPClient?
    private var diagnosticConnectionStart: TimeInterval?
    private var diagnosticOperation: (id:UUID,start:TimeInterval,transfer:Bool)?
    private var generation=UUID(); private var stderrPipe:Pipe?; private var diagnostics=""
    init(host:PortlaneCore.Host,sessionID:UUID=UUID(),browserPreferences:FileBrowserPreferences?=nil,reconnecting:Bool=false){
        self.host=host;self.sessionID=sessionID;self.reconnecting=reconnecting
        initialRemotePath=browserPreferences?.remotePath
        let configured=browserPreferences?.localPath ?? UserDefaults.standard.string(forKey:"sftpLocalDirectory") ?? NSHomeDirectory()
        localPath=(configured as NSString).expandingTildeInPath
        visibility=browserPreferences?.visibility ?? SFTPFileVisibility()
        loadLocal(localPath)
    }
    private static func localRows(_ path:String)throws->[FileRow] {
        let keys:Set<URLResourceKey>=[.isDirectoryKey,.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey,.contentModificationDateKey]
        return try FileManager.default.contentsOfDirectory(at:URL(fileURLWithPath:path),includingPropertiesForKeys:Array(keys)).map { u in
            let a=try u.resourceValues(forKeys:keys)
            return FileRow(name:u.lastPathComponent,size:a.fileSize.map{UInt64(max(0,$0))},directory:a.isDirectory == true,regular:a.isRegularFile == true,symlink:a.isSymbolicLink == true,modified:a.contentModificationDate,mode:((try? FileManager.default.attributesOfItem(atPath:u.path))?[.posixPermissions] as? NSNumber)?.uint32Value)
        }.sorted{($0.directory != $1.directory) ? $0.directory : $0.name.localizedStandardCompare($1.name) == .orderedAscending}
    }
    func loadLocal(_ path:String){
        let expanded=(path as NSString).expandingTildeInPath
        let token=localRequest.begin();localLoading=true;localSelection=[]
        localQueue.async { [weak self] in
            let result=Result { try Self.localRows(expanded) }
            DispatchQueue.main.async { [weak self] in
                guard let self,self.localRequest.accepts(token) else{return}
                self.localLoading=false
                switch result {
                case .success(let rows):self.localPath=URL(fileURLWithPath:expanded).standardizedFileURL.path;self.local=rows
                case .failure(let error):self.record(.sftpOperationFailed,.error);self.failure=error.localizedDescription
                }
            }
        }
    }
    private static func rows(_ entries:[SFTPEntry])->[FileRow] {entries.map{FileRow(name:$0.name,size:$0.size,directory:$0.directory,regular:$0.regular,symlink:$0.symlink,modified:$0.modified,mode:$0.mode)}.sorted{($0.directory != $1.directory) ? $0.directory : $0.name.localizedStandardCompare($1.name) == .orderedAscending}}
    func startIfNeeded(){
        guard LocalVault.shared.unlocked,lifecycle.phase == .pending, lifecycle.begin() else{return}
        unlockCancelled=false;diagnosticConnectionStart=ProcessInfo.processInfo.systemUptime;record(.sftpStarted);cancellation=TransferCancellation()
        let current=generation;busy=true;status="Connecting…";connectionFailure=nil;diagnostics=""
        let host=self.host
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            let standard=Credentials.standardDirectTrust(host)
            DispatchQueue.main.async { [weak self] in
                guard let self,self.generation==current else{return}
                self.startConnection(current:current,standard:standard)
            }
        }
    }
    @MainActor private func startConnection(current:UUID,standard:Bool) {
        do {
            guard LocalVault.shared.unlocked else {throw VaultUnlockError.cancelled}
            var env=ProcessInfo.processInfo.environment
            for key in Array(env.keys) where key.hasPrefix("PORTLANE_ASKPASS") {env.removeValue(forKey:key)}
            env.removeValue(forKey:"SSH_ASKPASS_PROMPT")
            guard let helper=Bundle.main.executableURL?.path else{throw HostError.invalid("Missing SSH authentication helper.")}
            env["SSH_ASKPASS"]=helper;env["SSH_ASKPASS_REQUIRE"]="force";env["PORTLANE_ASKPASS"]="1";env["PORTLANE_DIAGNOSTIC_SESSION"]=sessionID.uuidString
                try WorkspacePromptBridge.environment(&env)
            if let b=try Credentials.broker(for:host,useSaved:true,standardTrust:standard,sessionID:sessionID){guard generation==current else{b.stop();return};b.environment(&env,helper:helper);broker=b}
            guard generation==current else{return}
            let defaultKeyFile = SSHKeyFiles.configuredDefault()
            try SSHKeyFiles.validateSelection(host, defaultKeyFile: defaultKeyFile)
            var args=try host.arguments(savedPassword:broker != nil,test:true,defaultKeyFile:defaultKeyFile)
            args.removeLast() // remove test command
            if let i=args.firstIndex(of:"--") {args.insert(contentsOf:["-s","-o","ControlMaster=no","-o","ControlPath=none","-o","ClearAllForwardings=yes","-o","PermitLocalCommand=no"],at:i)}
            args.append("sftp")
            let base=broker?.arguments(args,helper:helper) ?? args,host=self.host,environment=env
            let credentialEpoch=broker == nil ? nil : LocalVault.shared.epoch
            let credentialRevision=Credentials.revision(for:host)
            DispatchQueue.global(qos:.userInitiated).async { [weak self] in
                let configured=HostKeyVerification.arguments(base,helper:helper,host:host)
                let trustStillStandard=credentialEpoch == nil || Credentials.standardDirectTrust(host)
                DispatchQueue.main.async { [weak self] in
                    guard let self,self.generation==current else{return}
                    if let credentialEpoch,(credentialEpoch != LocalVault.shared.epoch || !Credentials.isCurrent(host,revision:credentialRevision)) {self.stop();self.unlockCancelled=true;self.status="Connection Cancelled";return}
                    if credentialEpoch != nil && (!trustStillStandard || !configured.contains(where:{$0.hasPrefix("KnownHostsCommand=")})) {self.stop(failed:true);self.status="Connection Failed";self.connectionFailure="SSH trust configuration changed. Reconnect and retry.";self.record(.sftpFailed,.error);return}
                    self.launchConnection(arguments:configured,env:environment,current:current)
                }
            }
        }catch{finishConnectionError(error)}
    }
    private func launchConnection(arguments:[String],env:[String:String],current:UUID) {
        do {
            let proc=Process(),inPipe=Pipe(),outPipe=Pipe(),errPipe=Pipe()
            monitorSocket=RemoteMonitorSocket()
            proc.executableURL=URL(fileURLWithPath:"/usr/bin/ssh");proc.arguments=monitorSocket?.masterArguments(arguments) ?? arguments;proc.environment=env
            proc.standardInput=inPipe;proc.standardOutput=outPipe;proc.standardError=errPipe
            stderrPipe=errPipe;process=proc
            errPipe.fileHandleForReading.readabilityHandler={ [weak self] handle in
                let data=handle.availableData;if data.isEmpty{handle.readabilityHandler=nil;return}
                let text=String(decoding:data,as:UTF8.self)
                DispatchQueue.main.async{guard let self,self.generation==current else{return};self.diagnostics=String((self.diagnostics+text).suffix(8000))}
            }
            proc.terminationHandler={ [weak self] p in
                DispatchQueue.main.async{
                    guard let self else{return}
                    if self.retiringProcess === p {self.retiringProcess=nil}
                    guard self.generation==current else{return}
                    let wasConnected=self.connected, interrupted=self.transferring
                    let failed = !wasConnected || p.terminationStatus != 0
                    let detail=self.diagnostics
                    self.record(.sftpExited,p.terminationStatus == 0 ? .info:.error,code:Int(p.terminationStatus))
                    if failed,let event=DiagnosticEvent.sshError(detail){self.record(event,.error)}
                    self.stop(failed:failed)
                    self.status=wasConnected ? "Disconnected (exit \(p.terminationStatus))" : "Connection Failed"
                    if failed || interrupted {
                        self.connectionFailure=(detail.isEmpty ? self.status:detail)+(interrupted ? "\n"+Self.interruptedTransferNotice:"")
                    }
                }
            }
            try proc.run()
            let connection=SFTPClient(input:outPipe.fileHandleForReading,output:inPipe.fileHandleForWriting);client=connection
            let requestedPath = initialRemotePath
            queue.async{[weak self] in
                do{try connection.initialize();let home=try connection.realpath(".");let path:String;let entries:[FileRow]
                    if let requestedPath, let resolved=try? connection.realpath(requestedPath), let rows=try? connection.list(resolved) {path=resolved;entries=Self.rows(rows)} else {path=home;entries=Self.rows(try connection.list(home))};DispatchQueue.main.async{guard let self,self.generation==current,self.lifecycle.ready() else{return};self.connectionDuration.markConnected(at:ProcessInfo.processInfo.systemUptime);self.remotePath=path;self.remote=entries;Diagnostics.shared.record(.sftpConnected,sessionID:self.sessionID,durationMS:self.diagnosticConnectionStart.map{Int((ProcessInfo.processInfo.systemUptime-$0)*1000)});self.busy=false;self.status="Connected";self.remoteSelection=[]}}
                catch{DispatchQueue.main.async{guard let self,self.generation==current else{return};let detail=self.diagnostics;if let event=DiagnosticEvent.sshError(detail){self.record(event,.error)};self.stop(failed:true);self.status="Connection Failed";self.record(.sftpFailed,.error);self.connectionFailure=error.localizedDescription+(detail.isEmpty ? "":"\n"+detail)}}
            }
        }catch{finishConnectionError(error)}
    }
    private static let interruptedTransferNotice="Transfer interrupted. Check the destination for incomplete files or folders before retrying. Transfers are not restarted automatically."
    private func finishConnectionError(_ error:Error){
        if (error as? VaultUnlockError) == .cancelled {
            stop();unlockCancelled=true;status="Connection Cancelled"
        }else{
            stop(failed:true);status="Connection Failed";record(.sftpFailed,.error);connectionFailure=error.localizedDescription
        }
    }
    func stop(failed:Bool=false){
        if let op=diagnosticOperation {
            Diagnostics.shared.record(op.transfer ? .sftpTransferFailed:.sftpOperationFailed,failed ? .error:.warning,sessionID:sessionID,operationID:op.id,durationMS:Int((ProcessInfo.processInfo.systemUptime-op.start)*1000))
            diagnosticOperation=nil
        }
        monitorSocket?.close();monitorSocket=nil;dismissTransferNotice()
        conflict?.resolve(.cancel);conflict=nil;generation=UUID();cancellation.cancel();client?.invalidate();broker?.stop();broker=nil
        stderrPipe?.fileHandleForReading.readabilityHandler=nil;stderrPipe=nil
        if let p=process,p.isRunning {
            retiringProcess=p;p.terminate()
            DispatchQueue.main.asyncAfter(deadline:.now()+1){if p.isRunning {_ = Darwin.kill(p.processIdentifier,SIGKILL)}}
        }
        process=nil;client=nil;busy=false;transferring=false;remote=[];remoteSelection=[];remotePath="."
        // Wait for cancelled work to unwind before allowing a replacement tab.
        workerDraining=true;let stoppedGeneration=generation
        queue.async { [weak self] in
            DispatchQueue.main.async { [weak self] in
                guard let self,self.generation==stoppedGeneration else{return}
                self.workerDraining=false
            }
        }
        connectionDuration.reset();lifecycle.end(failed:failed);status="Disconnected"
    }
    func dismissTransferNotice(){
        noticeTimer?.invalidate();noticeTimer=nil;transferNotice=nil
    }
    private func showNotice(_ kind:SFTPNoticeKind,detail:String?=nil){
        transferNotice=SFTPTransientNotice(kind:kind,detail:detail,now:ProcessInfo.processInfo.systemUptime)
        scheduleNoticeDismissal()
    }
    func pauseNotice(_ pause:Bool){
        guard var notice=transferNotice,notice.paused != pause else{return}
        notice.setPaused(pause,now:ProcessInfo.processInfo.systemUptime);transferNotice=notice
        scheduleNoticeDismissal()
    }
    private func scheduleNoticeDismissal(){
        noticeTimer?.invalidate();noticeTimer=nil
        guard let notice=transferNotice,!notice.paused else{return}
        let remaining=notice.remaining(at:ProcessInfo.processInfo.systemUptime)
        guard remaining>0 else{dismissTransferNotice();return}
        let timer=Timer(timeInterval:remaining,repeats:false){[weak self] _ in
            guard let self,self.transferNotice?.id==notice.id,self.transferNotice?.paused==false else{return}
            self.scheduleNoticeDismissal()
        }
        noticeTimer=timer;RunLoop.main.add(timer,forMode:.common)
    }
    func cancel(){
        guard transferring else{return}
        guard !cancellation.cancelled else{return}
        cancellation.cancel();conflict?.resolve(.cancel);conflict=nil;status="Cancelling…"
    }
    private func perform(_ label:String,transfer:Bool=false,notice:SFTPNoticeKind?=nil,_ operation:@escaping(SFTPClient,UUID)throws->Void){
        guard let connection=client,connected,!busy else{return}
        let operationID=UUID(), started=ProcessInfo.processInfo.systemUptime
        diagnosticOperation=(operationID,started,transfer)
        let signposter=Diagnostics.shared.signposter
        let interval=DiagnosticPreferences.enabled() && DiagnosticPreferences.performance() ? signposter.beginInterval("SFTP Operation",id:signposter.makeSignpostID()) : nil
        Diagnostics.shared.record(transfer ? .sftpTransferStarted:.sftpOperationStarted,sessionID:sessionID,operationID:operationID)
        let current=generation;busy=true;transferring=transfer;transferDirection=transfer ? label : "";progress=0;transferText=label;bytesPerSecond=0;status=label;failure=nil;dismissTransferNotice()
        queue.async{[weak self] in
            defer { if let interval { signposter.endInterval("SFTP Operation",interval) } }
            guard let self else{return}
            do{
                try operation(connection,current)
                DispatchQueue.main.async{
                    guard self.generation==current else{return}
                    self.diagnosticOperation=nil;self.busy=false;self.transferring=false;self.status="Connected"
                    Diagnostics.shared.record(transfer ? .sftpTransferCompleted:.sftpOperationCompleted,sessionID:self.sessionID,operationID:operationID,durationMS:Int((ProcessInfo.processInfo.systemUptime-started)*1000))
                    if transfer{self.progress=1;self.transferText="Transfer complete"}
                    if let notice{self.showNotice(notice)}
                }
            }catch{
                DispatchQueue.main.async{
                    guard self.generation==current else{return}
                    self.diagnosticOperation=nil;self.busy=false;self.transferring=false;self.status="Connected";self.transferText=error.localizedDescription
                    if case SFTPError.cancelled = error {
                        Diagnostics.shared.record(.sftpTransferCancelled,.info,sessionID:self.sessionID,operationID:operationID,durationMS:Int((ProcessInfo.processInfo.systemUptime-started)*1000))
                        self.showNotice(.cancelled,detail:"Transfer cancelled. Completed files may remain. For uploads, enable Hidden Files in the Remote pane to check for partial files named .portlane-<UUID>.part before retrying.")
                    }else{
                        Diagnostics.shared.record(transfer ? .sftpTransferFailed:.sftpOperationFailed,.error,code:DiagnosticErrorCode.sftp(error),sessionID:self.sessionID,operationID:operationID,durationMS:Int((ProcessInfo.processInfo.systemUptime-started)*1000))
                        if case SFTPError.protocolError = error {
                            self.stop(failed:true);self.status="Disconnected · SFTP Error";self.connectionFailure=error.localizedDescription+(transfer ? "\n"+Self.interruptedTransferNotice:"")
                        }else{self.failure=error.localizedDescription}
                    }
                }
            }
        }
    }
    private func publishRemote(_ client:SFTPClient,path:String,current:UUID)throws{let entries=Self.rows(try client.list(path));DispatchQueue.main.async{guard self.generation==current else{return};self.remotePath=path;self.remote=entries;self.remoteSelection=[]}}
    func loadRemote(_ path:String){perform("Reading remote directory…"){client,current in let resolved=try client.realpath(path);try self.publishRemote(client,path:resolved,current:current)}}
    func parent(remote:Bool){if remote{loadRemote(remotePath == "/" ? "/":(remotePath as NSString).deletingLastPathComponent.isEmpty ? "/":(remotePath as NSString).deletingLastPathComponent)}else{loadLocal((localPath as NSString).deletingLastPathComponent)}}
    func enter(_ item:FileRow,remote:Bool){guard item.directory || item.symlink else{return};if remote{if let path=try? SFTPClient.child(remotePath,item.name){loadRemote(path)}}else{loadLocal(URL(fileURLWithPath:localPath).appendingPathComponent(item.name).path)}}
    var operationGeneration: UUID { generation }
    func edit(remote isRemote:Bool,operation:String,name:String="",items:[FileRow]){
        guard LocalVault.shared.unlocked, !busy,!previousConnectionClosing,(isRemote ? connected : !localLoading) else{return}
        let path=isRemote ? remotePath:localPath
        let notice:SFTPNoticeKind = operation == "mkdir" ? .createdFolder : operation == "rename" ? .renamed : .deleted
        do{
            if operation != "delete"{_=try SFTPClient.child(path,name)}
            if isRemote {perform("Updating remote files…",notice:notice){client,current in
                switch operation{case "mkdir":try client.mkdir(SFTPClient.child(path,name));case "rename":if let item=items.first{let target=try SFTPClient.child(path,name);do{_=try client.stat(target);throw SFTPError.destinationExists}catch SFTPError.status(2,_){};try client.rename(SFTPClient.child(path,item.name),to:target)};default:for item in items{try client.remove(SFTPClient.child(path,item.name),directory:item.directory && !item.symlink)}}
                try self.publishRemote(client,path:path,current:current)
            }} else {
                let base=URL(fileURLWithPath:path);let fm=FileManager.default
                switch operation{case "mkdir":try fm.createDirectory(at:base.appendingPathComponent(name),withIntermediateDirectories:false);case "rename":if let item=items.first{try fm.moveItem(at:base.appendingPathComponent(item.name),to:base.appendingPathComponent(name))};default:for item in items{try fm.trashItem(at:base.appendingPathComponent(item.name),resultingItemURL:nil)}};loadLocal(path);showNotice(notice)
            }
        }catch{failure=error.localizedDescription}
    }
    func transfer(upload:Bool,items:[FileRow],destinationFolder:String?=nil,externalRoots:[String:URL]=[:]){
        guard LocalVault.shared.unlocked,connected,!busy,!localLoading,!previousConnectionClosing else{return}
        guard Set(items.map(\.name)).count == items.count, externalRoots.isEmpty || upload else{return}
        if let destinationFolder, (try? TransferDirectory.validate(destinationFolder)) == nil {return}
        let configured=UserDefaults.standard.object(forKey:"sftpMaxDownloadGiB") as? Int ?? 100
        let limit=UInt64(max(1,min(configured,1024)))*1024*1024*1024
        let lp=localPath,rp=remotePath;guard !items.isEmpty else{return}
        guard items.allSatisfy({!$0.symlink && ($0.directory || $0.regular)}) else{failure="Only regular files and directories can be transferred; symbolic links are not followed.";return}
        let token=TransferCancellation();cancellation=token
        perform(upload ? "Uploading…":"Downloading…",transfer:true,notice:upload ? .uploaded : .downloaded){client,current in
            var completed=0;var visited=0;let start=ProcessInfo.processInfo.systemUptime;var bytes:UInt64=0
            var meter=TransferProgress()
            let browserRoot=try TransferDirectory(root:URL(fileURLWithPath:lp))
            let localRoot:TransferDirectory
            let remoteRoot:String
            if let folder=destinationFolder {
                if upload {
                    localRoot=browserRoot
                    remoteRoot=try SFTPClient.child(rp,folder)
                    guard try client.stat(remoteRoot).directory else { throw SFTPError.protocolError("Remote destination is no longer a directory.") }
                } else {
                    localRoot=try browserRoot.child(folder)
                    remoteRoot=rp
                }
            } else { localRoot=browserRoot;remoteRoot=rp }
            func report(_ value:UInt64,_ expected:UInt64?,_ name:String,_ depth:Int,force:Bool=false){
                let now=ProcessInfo.processInfo.systemUptime
                let fraction=depth==0 ? (expected.map{$0>0 ? min(1,Double(value)/Double($0)):0} ?? 0) : 0
                guard let total=meter.update(completed:completed,total:items.count,fileFraction:fraction,now:now,force:force) else{return}
                let speed=(Double(bytes)+Double(value))/max(0.1,now-start)
                DispatchQueue.main.async{guard self.generation==current else{return};self.progress=total;self.transferText=name;self.bytesPerSecond=speed}
            }
            var batchChoice:ConflictChoice?
            func remoteEntry(_ path:String)throws->SFTPEntry? {
                do{return try client.stat(path)}catch SFTPError.status(2,_){return nil}
            }
            func choose(_ existing:SFTPEntry,_ incoming:SFTPEntry,_ depth:Int)throws->ConflictChoice {
                let allowed=existing.regular && incoming.regular && (!upload || client.supportsAtomicReplace)
                if let choice=batchChoice,choice != .overwrite || allowed{return choice}
                let request=TransferConflict(existing:existing,incoming:incoming,canOverwrite:allowed,multiple:items.count>1 || depth>0)
                DispatchQueue.main.async{if self.generation==current && !token.cancelled{self.conflict=request}else{request.resolve(.cancel)}}
                let (choice,all)=request.wait(token)
                DispatchQueue.main.async{if self.conflict?.id==request.id{self.conflict=nil}}
                if token.cancelled || choice == .cancel {throw SFTPError.cancelled}
                if all{batchChoice=choice}
                return choice
            }
            func copy(_ parent:TransferDirectory,_ name:String,_ remote:String,_ directory:Bool,_ expected:UInt64?,_ depth:Int)throws{
                visited += 1;guard visited<=200000 else{throw SFTPError.protocolError("Transfer item count exceeds limit.")};guard depth<64 else{throw SFTPError.protocolError("Folder nesting exceeds limit.")};if token.cancelled{throw SFTPError.cancelled}
                var destinationName=name, destinationRemote=remote
                var replacement:SFTPEntry?
                let incoming:SFTPEntry
                if upload {guard let entry=try parent.entry(name) else{throw SFTPError.destinationExists};incoming=entry}
                else{incoming=try client.stat(remote)}
                let existing=try (upload ? remoteEntry(remote) : parent.entry(name))
                if let existing {
                    switch try choose(existing,incoming,depth) {
                    case .cancel:throw SFTPError.cancelled
                    case .skip:return
                    case .overwrite:replacement=existing
                    case .keepBoth:
                        let ext=directory ? "" : (name as NSString).pathExtension
                        let stem=ext.isEmpty ? name : (name as NSString).deletingPathExtension
                        var found=false
                        for n in 1...10000 {
                            let candidate=stem+" (\(n))"+(ext.isEmpty ? "":"."+ext)
                            let candidateRemote=try SFTPClient.child((remote as NSString).deletingLastPathComponent,candidate)
                            if try (upload ? remoteEntry(candidateRemote) : parent.entry(candidate)) == nil {
                                destinationName=candidate;destinationRemote=candidateRemote;found=true;break
                            }
                        }
                        guard found else{throw SFTPError.destinationExists}
                    }
                }
                if directory{
                    let folder=try parent.child(upload ? name : destinationName,create:!upload)
                    if upload{try client.mkdir(destinationRemote);for item in try folder.entries(){guard !item.symlink,item.regular || item.directory else{throw SFTPError.protocolError("Unsupported file type: \(item.name)")};try copy(folder,item.name,SFTPClient.child(destinationRemote,item.name),item.directory,item.size,depth+1)}}
                    else{guard try client.stat(remote).directory else{throw SFTPError.protocolError("Remote folder changed or is a symbolic link.")};for item in try client.list(remote){guard !item.symlink,item.regular || item.directory else{throw SFTPError.protocolError("Unsupported file type: \(item.name)")};try copy(folder,item.name,SFTPClient.child(remote,item.name),item.directory,item.size,depth+1)}}
                }else{var count:UInt64=0;let update:(UInt64)->Void={value in count=value;report(value,expected,name,depth)};if upload{try client.upload(parent,name:name,to:destinationRemote,replacing:replacement,cancel:{token.cancelled},progress:update)}else{guard bytes<=limit else{throw SFTPError.protocolError("Download exceeds configured batch limit.")};try client.download(remote,to:parent,name:destinationName,replacing:replacement,maxBytes:limit-bytes,expectedSize:expected,cancel:{token.cancelled},progress:update)};bytes += count}
            }
            do{for item in items{
                let root = try externalRoots[item.name].map { try TransferDirectory(root:$0) } ?? localRoot
                try copy(root,item.name,SFTPClient.child(remoteRoot,item.name),item.directory,item.size,0);completed += 1;report(0,nil,item.name,0,force:true)
            }}
            catch SFTPError.cancelled {
                // The worker has drained the current SFTP request and closed
                // its file handle. Refresh on that same connection, never
                // start another connection or restart the transfer.
                DispatchQueue.main.async{if self.generation==current{self.loadLocal(lp)}}
                try self.publishRemote(client,path:rp,current:current)
                throw SFTPError.cancelled
            }
            catch{if !token.cancelled {try? self.publishRemote(client,path:rp,current:current)};DispatchQueue.main.async{if self.generation==current{self.loadLocal(lp)}};throw error}
            try self.publishRemote(client,path:rp,current:current);DispatchQueue.main.async{if self.generation==current{self.loadLocal(lp)}}
        }
    }
}

struct SFTPWorkspaceView:View {
    @ObservedObject var model:FileWorkspace;let c:Chrome;let reconnect:()->Void;let activatePane:()->Void
    @State private var action:String?;@State private var actionRemote=false;@State private var actionName="";@State private var actionItems:[FileRow]=[]
    @State private var actionPath=""
    @State private var actionGeneration:UUID?
    @State private var actionEpoch:UUID?
    @State private var localDraft="";@State private var remoteDraft=""
    @State private var showNoticeDetails=false
    @State private var noticeHovered=false
    @State private var noticeScrollbarWidth:CGFloat=0
    private func updateNoticeScrollbar() {
        guard let scroll=model.remoteFocusTable?.enclosingScrollView, let bar=scroll.verticalScroller, scroll.hasVerticalScroller else {noticeScrollbarWidth=0;return}
        let overflow=(scroll.documentView?.frame.height ?? 0)>scroll.contentView.bounds.height+1
        let width:CGFloat=overflow ? bar.frame.width : 0
        if noticeScrollbarWidth != width {noticeScrollbarWidth=width}
    }
    @AppStorage(SFTPTransferDisplay.storageKey) private var storedTransferDisplay = SFTPTransferDisplay.defaultMode.rawValue
    private var transferDisplay: SFTPTransferDisplay { SFTPTransferDisplay(stored: storedTransferDisplay) }
    private var transferAreaHeight: CGFloat {
        CGFloat(transferDisplay.reservedHeight(transferring: model.transferring, hasNotice: model.transferNotice != nil || connectionIssue))
    }
    private var reconnectInProgress:Bool { model.reconnecting && (model.lifecycle.phase == .pending || model.lifecycle.phase == .opening) }
    private var connectionIssue:Bool { model.reconnectAvailable || reconnectInProgress }
    private var noticeDetail: String? { connectionIssue ? (model.connectionFailure ?? model.status) : model.transferNotice?.detail }
    private func updateNoticePause(){model.pauseNotice(noticeHovered || showNoticeDetails)}
    var body:some View {
        VStack(spacing:0){
            HSplitView{filePane(false).frame(minWidth:220);filePane(true).frame(minWidth:220)}
                .overlay(alignment: .bottomTrailing) {
                    transferArea
                        .padding(.bottom, CGFloat(ScriptsPanelLayout.headerHeight))
                }
        }.buttonStyle(PortlaneButtonStyle()).background(c.terminal)
        .onAppear{localDraft=model.localPath;remoteDraft=model.remotePath;DispatchQueue.main.async{[weak model] in model?.startIfNeeded()}}
        .onChange(of:model.transferNotice?.id){_,_ in noticeHovered=false;showNoticeDetails=false;updateNoticePause()}
        .onChange(of:model.connectionFailure){_,_ in showNoticeDetails=false}
        .onChange(of:transferDisplay){_,_ in noticeHovered=false;showNoticeDetails=false;updateNoticePause()}
        .onChange(of:showNoticeDetails){_,_ in updateNoticePause()}
        .onDisappear{noticeHovered=false;showNoticeDetails=false;model.pauseNotice(false)}
        .onReceive(NotificationCenter.default.publisher(for: LocalVault.didLock)) { _ in action=nil;actionItems=[];actionName="";actionEpoch=nil }
        .onChange(of:model.lifecycle.phase){_,phase in
            if phase == .disconnected || phase == .failed {
                if actionRemote {action=nil}
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .portlaneUpload)) { note in
            if note.object as? FileWorkspace === model { requestTransfer(true) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .portlaneDownload)) { note in
            if note.object as? FileWorkspace === model { requestTransfer(false) }
        }
        .onChange(of:model.localPath){_,v in localDraft=v}.onChange(of:model.remotePath){_,v in remoteDraft=v}
        .sheet(item:$model.conflict){request in
            TransferConflictSheet(request:request).portlaneSheetSurface()
        }
        .onDisappear{model.conflict?.resolve(.cancel)}
        .sheet(isPresented:Binding(get:{model.failure != nil},set:{if !$0{model.failure=nil}})){PortlaneNoticeDialog(title: "File Operation", message: model.failure ?? "", close: {model.failure=nil})}
        .sheet(isPresented:Binding(get:{action != nil},set:{if !$0{action=nil}})){operationSheet.portlaneSheetSurface()}
    }
    // Keep routine notices compact and non-modal; preserve the full warning
    // (including the partial-upload filename) in a selectable details popover.
    @ViewBuilder private var transferArea: some View {
        if connectionIssue || model.transferring || model.transferNotice != nil {
            if transferDisplay == .bottomBar {
                transferContent(floating: false)
                    .frame(maxWidth: .infinity)
                    .frame(height: transferAreaHeight)
                    .background(c.panel)
                    .overlay(alignment: .top) { c.border.frame(height: 1).allowsHitTesting(false) }
            } else {
                transferContent(floating: true)
                    .modifier(PortlaneFloatingNoticeStyle(c: c,
                        maximumWidth: connectionIssue || model.transferring ? 320 : 280,
                        scrollbarWidth: noticeScrollbarWidth))
                    .onAppear {updateNoticeScrollbar()}
                    .onReceive(Timer.publish(every:0.25,on:.main,in:.common).autoconnect()){_ in updateNoticeScrollbar()}
            }
        }
    }
    @ViewBuilder private func transferContent(floating: Bool) -> some View {
        if connectionIssue {
            noticeRow(reconnectInProgress ? "Reconnecting…" : "Connection lost.",detail:noticeDetail,floating:floating)
        } else if model.transferring {
            if floating { floatingTransferCard } else { transferBar }
        } else if let notice = model.transferNotice {
            noticeRow(notice.kind.title, detail: notice.detail, floating: floating)
                .id(notice.id)
        }
    }
    private func noticeRow(_ title:String,detail:String?,floating: Bool = false) -> some View {
        PortlaneOperationNotice(c:c, title:title, detail:detail, floating:floating,
            connectionIssue:connectionIssue, reconnecting:reconnectInProgress,
            reconnectDisabled:model.previousConnectionClosing || reconnectInProgress,
            notice:connectionIssue ? nil : model.transferNotice,
            showDetails:$showNoticeDetails, hover:{noticeHovered=$0;updateNoticePause()},
            action:{if connectionIssue { reconnect() } else {showNoticeDetails=false;model.dismissTransferNotice()}})
    }
    private var transferBar: some View {
        VStack(alignment: .leading, spacing: 0) {
            transferSummary
            HStack(alignment: .center, spacing: 8) {
                ProgressView(value: model.progress)
                    .progressViewStyle(.linear).tint(c.green)
                    .accessibilityLabel("Transfer Progress")
                    .frame(maxWidth: .infinity)
                ToolButton(symbol: .closeCircle, title: "Cancel Transfer", color: c.muted) { model.cancel() }
                    .disabled(model.status == "Cancelling…")
            }
        }.padding(.horizontal, 10).padding(.vertical, 5).background(c.panel)
    }
    private var transferLabel: String {
        model.status == "Cancelling…" ? "Cancelling…" : "\(model.transferDirection) \(model.transferText == model.transferDirection ? "" : model.transferText)"
    }
    private var transferPercent: String { "\(Int(min(1, max(0, model.progress)) * 100))%" }
    private var transferSpeed: String {
        ByteCountFormatter.string(fromByteCount: Int64(max(0, model.bytesPerSecond)), countStyle: .file) + "/s"
    }
    private var transferSummary: some View {
        HStack(spacing: 8) {
            Text(transferLabel).font(.system(size: 11, weight: .medium)).lineLimit(1)
            Spacer(minLength: 4)
            Text(transferPercent + " · " + transferSpeed)
                .font(.system(size: 10)).monospacedDigit().foregroundStyle(c.muted).lineLimit(1)
        }
    }
    private var floatingTransferCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                PortlaneIcon(glyph: .arrowUp, color: c.green)
                    .rotationEffect(.degrees(model.transferDirection == "Downloading…" ? 180 : 0))
                    .accessibilityHidden(true)
                Text(transferLabel).font(.system(size: 11, weight: .medium)).foregroundStyle(c.text)
                    .lineLimit(1).help(transferLabel)
                Spacer(minLength: 4)
                ToolButton(symbol: .close, title: "Cancel Transfer", color: c.muted) { model.cancel() }
                    .disabled(model.status == "Cancelling…")
            }
            ProgressView(value: model.progress)
                .progressViewStyle(.linear).tint(c.green)
                .accessibilityLabel("Transfer Progress")
                .frame(maxWidth: .infinity)
            HStack {
                Text(transferSpeed).foregroundStyle(c.muted)
                Spacer()
                Text(transferPercent).foregroundStyle(c.text)
            }.font(.system(size: 10)).monospacedDigit().lineLimit(1)
        }.padding(10)
    }
    private func selected(_ remote:Bool)->[FileRow]{let ids=remote ? model.remoteSelection:model.localSelection;return (remote ? model.remote:model.local).filter{ids.contains($0.id) && model.visibility.permits($0.name, remote: remote)}}
    private func requestTransfer(_ upload:Bool){guard !model.busy,!model.localLoading,model.connected,action == nil,model.failure == nil else{return};let items=selected(!upload);guard !items.isEmpty else{return};model.transfer(upload:upload,items:items)}
    private func request(_ remote:Bool,_ operation:String){guard LocalVault.shared.unlocked,action == nil,model.failure == nil,!model.busy,!model.previousConnectionClosing,(remote ? model.connected : !model.localLoading) else{return};actionRemote=remote;actionItems=selected(remote);actionPath=remote ? model.remotePath:model.localPath;actionGeneration=model.operationGeneration;actionEpoch=LocalVault.shared.epoch;actionName=operation=="rename" ? actionItems.first?.name ?? "":"";action=operation}
    private var operationSheet:some View{
        VStack(alignment:.leading,spacing:PortlanePopupDesign.spacing){PortlanePopupHeader(action == "mkdir" ? "New Folder" : action?.capitalized ?? "File Operation");if action=="mkdir" || action=="rename"{TextField("Name",text:$actionName.singleLine()).lineLimit(1).portlaneField()}else{Text("\(actionItems.count) selected item(s). \(action=="delete" ? (actionRemote ? "Remote deletion is permanent. Only empty directories can be removed.":"Local items will be moved to Trash."):"")").fixedSize(horizontal:false,vertical:true)};PortlaneSurfaceDivider();PortlaneDialogActions(confirmTitle: action == "mkdir" ? "Create" : action == "rename" ? "Rename" : action == "delete" ? "Delete" : "Continue", destructive: action == "delete", defaultAction: action == "mkdir" || action == "rename", cancel: {action=nil}, confirm: {guard let op=action,["mkdir","rename","delete"].contains(op) else{return};action=nil;guard LocalVault.shared.unlocked,actionEpoch==LocalVault.shared.epoch,actionGeneration==model.operationGeneration,actionPath==(actionRemote ? model.remotePath:model.localPath),op=="mkdir" || (actionItems==selected(actionRemote) && !actionItems.isEmpty) else{if LocalVault.shared.unlocked{model.failure="File selection or connection changed. Try again."};return};model.edit(remote:actionRemote,operation:op,name:actionName,items:actionItems)})}.padding(PortlanePopupDesign.padding).frame(width:420).buttonStyle(PortlaneButtonStyle(height:34))
    }
    private func hiddenFilesToggle(remote: Bool) -> some View {
        let visible = model.visibility.showsHidden(remote: remote)
        let pane = remote ? "Remote" : "Local"
        return ToolButton(symbol: .eye,
                   title: visible ? "Hide Hidden Files (\(pane))" : "Show Hidden Files (\(pane))",
                   color: visible ? c.green : c.muted) {
            model.visibility.toggle(remote: remote)
        }
        .accessibilityValue(Text(visible ? "Visible" : "Hidden"))
        .accessibilityAddTraits(visible ? .isSelected : [])
    }
    private func dropPlan(_ payloads:[SFTPDragPayload], urls:[URL], remote:Bool, folder:FileRow?) -> (items:[FileRow],roots:[String:URL])? {
        guard LocalVault.shared.unlocked,!model.busy,!model.previousConnectionClosing,!model.localLoading,model.connected,action == nil,model.failure == nil else{return nil}
        if let folder {
            guard folder.directory,!folder.symlink,(remote ? model.remote:model.local).contains(folder) else{return nil}
        }
        if !urls.isEmpty {
            guard remote,payloads.isEmpty else{return nil}
            var items:[FileRow]=[];var roots:[String:URL]=[:]
            for url in urls {
                guard url.isFileURL, (try? TransferDirectory.validate(url.lastPathComponent)) != nil,
                      roots[url.lastPathComponent] == nil,
                      let values=try? url.resourceValues(forKeys:[.isDirectoryKey,.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]),
                      values.isSymbolicLink == false,values.isDirectory == true || values.isRegularFile == true else{return nil}
                roots[url.lastPathComponent]=url.deletingLastPathComponent()
                items.append(FileRow(name:url.lastPathComponent,size:values.fileSize.map{UInt64(max(0,$0))},directory:values.isDirectory == true,regular:values.isRegularFile == true,symlink:false,modified:nil,mode:nil))
            }
            return (items,roots)
        }
        guard let names=SFTPDragPayload.names(payloads,session:model.id,destinationRemote:remote,sourceDirectory:remote ? model.localPath:model.remotePath) else{return nil}
        let source=remote ? model.local:model.remote
        let items=names.compactMap { name in source.first { $0.name==name && model.visibility.permits($0.name,remote:!remote) && !$0.symlink && ($0.directory || $0.regular) } }
        return items.count == names.count ? (items,[:]) : nil
    }
    private func filePane(_ remote:Bool)->some View{
        let all=remote ? model.remote:model.local;let entries=all.filter{model.visibility.permits($0.name, remote: remote)};let selection=remote ? $model.remoteSelection:$model.localSelection;let disabled = !LocalVault.shared.unlocked || model.busy || model.previousConnectionClosing || (remote ? !model.connected : model.localLoading)
        let directory = remote ? model.remotePath : model.localPath
        func directoryCurrent() -> Bool {
            LocalVault.shared.unlocked && action == nil && model.failure == nil && !model.busy && !model.previousConnectionClosing && (remote ? model.connected : !model.localLoading)
                && directory == (remote ? model.remotePath : model.localPath)
        }
        func stillCurrent(_ item:FileRow) -> Bool {
            directoryCurrent() && model.visibility.permits(item.name,remote:remote)
                && (remote ? model.remote : model.local).contains(item)
        }
        return VStack(alignment:.leading,spacing:0){
            HStack(spacing:WorkspaceToolbarLayout.actionGap){Text(remote ? "Remote":"Local").font(.system(size:12,weight:.semibold));if remote && (model.lifecycle.phase == .pending || model.lifecycle.phase == .opening) {ProgressView().controlSize(.mini).accessibilityLabel("Connecting")} else if !remote && model.localLoading {ProgressView().controlSize(.mini).accessibilityLabel("Reading Local Directory")};Spacer();hiddenFilesToggle(remote:remote);c.border.frame(width:1,height:14).padding(.horizontal, WorkspaceToolbarLayout.actionGap).allowsHitTesting(false);ToolButton(symbol:.arrowUp,title:"Parent Folder",color:c.muted){model.parent(remote:remote)}.disabled(disabled);ToolButton(symbol:.refresh,title:"Refresh",color:c.muted){if remote{model.loadRemote(model.remotePath)}else{model.loadLocal(model.localPath)}}.disabled(disabled);ToolButton(symbol:.folderPlus,title:"New Folder",color:c.muted){request(remote,"mkdir")}.disabled(disabled)}.padding(.leading,WorkspaceToolbarLayout.contentInset).padding(.trailing,WorkspaceToolbarLayout.toolbarInset).frame(height:CGFloat(ScriptsPanelLayout.headerHeight)).background(c.panel)
            TextField("Directory",text:(remote ? $remoteDraft:$localDraft).singleLine()).lineLimit(1).portlaneField().font(.system(size:11,design:.monospaced)).padding(.horizontal,WorkspaceToolbarLayout.contentInset).padding(.vertical,6).onSubmit{if remote{model.loadRemote(remoteDraft)}else{model.loadLocal(localDraft)}}.disabled(disabled)
            HStack(spacing:WorkspaceToolbarLayout.actionGap){Text("Name");Spacer(minLength:0);Text("Size").frame(width:WorkspaceToolbarLayout.fileSizeColumnWidth,alignment:.trailing);Text("Modified").frame(width:WorkspaceToolbarLayout.fileModifiedColumnWidth,alignment:.trailing)}.font(.system(size:10,weight:.medium)).foregroundStyle(c.muted).padding(.horizontal,WorkspaceToolbarLayout.contentInset).frame(height:WorkspaceToolbarLayout.fileColumnHeaderHeight).background(c.panel)
            SFTPFileTable(entries: entries, selection: selection.wrappedValue, disabled: disabled, c: c,
                activate: { model.prefersRemoteFocus = remote; activatePane() },
                registerFocusTable: { table in
                    if remote { model.remoteFocusTable = table } else { model.localFocusTable = table }
                }, select: { selection.wrappedValue = $0 },
                open: { if stillCurrent($0) { model.enter($0,remote:remote) } },
                menu: { item in
                    [ ("Open", !disabled && selection.wrappedValue.count == 1 && (item.directory || item.symlink), { guard stillCurrent(item) else{return};model.enter(item,remote:remote) }),
                      ("Rename", !disabled && selection.wrappedValue.count == 1, { guard stillCurrent(item) else{return};selection.wrappedValue=[item.id];request(remote,"rename") }),
                      ("Delete", !disabled, { guard stillCurrent(item) else{return};if !selection.wrappedValue.contains(item.id){selection.wrappedValue=[item.id]};request(remote,"delete") }),
                      (remote ? "Download":"Upload", !model.busy && !model.localLoading && model.connected, { guard stillCurrent(item) else{return};if !selection.wrappedValue.contains(item.id){selection.wrappedValue=[item.id]};requestTransfer(!remote) }),
                      ("Copy Path", !disabled && selection.wrappedValue.count == 1, { guard stillCurrent(item) else { return }; let path = (directory as NSString).appendingPathComponent(item.name); NSPasteboard.general.clearContents(); NSPasteboard.general.setString(path, forType: .string) }) ]
                }, backgroundMenu: {
                    [ ("New Folder", !disabled, { guard directoryCurrent() else { return }; request(remote,"mkdir") }),
                      ("Refresh", !disabled, { guard directoryCurrent() else { return }; if remote { model.loadRemote(directory) } else { model.loadLocal(directory) } }),
                      ("Copy Current Path", !disabled, { guard directoryCurrent() else { return }; NSPasteboard.general.clearContents(); NSPasteboard.general.setString(directory, forType: .string) }) ]
                }, dragPayload: { item in
                    guard !item.symlink, item.directory || item.regular else{return nil}
                    return SFTPDragPayload(session:model.id,remote:remote,directory:directory,name:item.name)
                }, canDrop: { payloads,urls,folder in
                    dropPlan(payloads,urls:urls,remote:remote,folder:folder) != nil
                }, drop: { payloads,urls,folder in
                    guard let plan=dropPlan(payloads,urls:urls,remote:remote,folder:folder) else{return false}
                    model.transfer(upload:remote,items:plan.items,destinationFolder:folder?.name,externalRoots:plan.roots);return true
                })
                .frame(maxWidth:.infinity,maxHeight:.infinity)
            if transferAreaHeight > 0 {
                Color.clear.frame(height: transferAreaHeight).accessibilityHidden(true).allowsHitTesting(false)
            }
            HStack(spacing:WorkspaceToolbarLayout.actionGap){Text("\(entries.count) items · \(selection.wrappedValue.count) selected").font(.caption).foregroundStyle(c.muted);Spacer();ToolButton(symbol:.pencil,title:"Rename",color:c.muted){request(remote,"rename")}.disabled(disabled || selection.wrappedValue.count != 1);ToolButton(symbol:.trash,title:"Delete",color:c.muted){request(remote,"delete")}.disabled(disabled || selection.wrappedValue.isEmpty)}.padding(.leading,WorkspaceToolbarLayout.contentInset).padding(.trailing,WorkspaceToolbarLayout.toolbarInset).frame(height:CGFloat(ScriptsPanelLayout.headerHeight)).background(c.panel)
                .overlay(alignment: .top) { c.border.frame(height: 1).allowsHitTesting(false) }
        }.background(c.terminal)
    }
}

// Shared transfer and connection notice, in either presentation mode.
struct PortlaneOperationNotice: View {
    let c: Chrome
    let title: String
    let detail: String?
    let floating: Bool
    let connectionIssue: Bool
    let reconnecting: Bool
    let reconnectDisabled: Bool
    let notice: SFTPTransientNotice?
    @Binding var showDetails: Bool
    let hover: (Bool) -> Void
    let action: () -> Void
    var body: some View {
        let tone = connectionIssue ? c.red : c.green
        let noticeTint = tone.opacity(c.light ? 0.06 : 0.14)
        let noticeBorder = tone.opacity(c.light ? 0.18 : 0.22)
        return HStack(spacing: 8) {
            if let detail {
                ToolButton(symbol:.info,title:connectionIssue ? "Show connection details" : "Show cancellation and partial-file details",color:tone) {showDetails.toggle()}
                    .popover(isPresented:$showDetails,arrowEdge:.top) {
                        VStack(alignment:.leading,spacing:8) {
                            Text(connectionIssue ? "Connection Details" : "Transfer Cancelled").font(.headline).foregroundStyle(c.text)
                            ScrollView { Text(detail).font(.caption).foregroundStyle(c.text).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading) }.frame(height:100)
                            HStack { Spacer();Button("Close"){showDetails=false} }
                        }.padding(12).frame(width:350).background(c.panel)
                    }
            } else {
                PortlaneIcon(glyph:.info,color:tone).portlaneIconControlFrame()
            }
            noticeBorder.frame(width:1,height:16).allowsHitTesting(false)
            if floating && (connectionIssue || notice?.kind == .cancelled) {
                VStack(alignment:.leading,spacing:3) {
                    Text(connectionIssue ? title : "Transfer cancelled").font(.caption.weight(.medium)).foregroundStyle(c.text)
                    Text(connectionIssue ? (reconnecting ? "Restoring connection." : "Reconnect to continue.") : "Completed files may remain.").font(.caption2).foregroundStyle(c.muted)
                }.fixedSize(horizontal:false,vertical:true)
            } else {
                Text(title).font(.caption).foregroundStyle(c.text).lineLimit(floating ? 2 : 1).fixedSize(horizontal:false,vertical:floating)
            }
            Spacer(minLength:4)
            if connectionIssue {
                noticeBorder.frame(width:1,height:16).allowsHitTesting(false)
                ToolButton(symbol:.refresh,title:reconnecting ? "Reconnecting" : "Reconnect",color:c.muted,action:action).disabled(reconnectDisabled)
            } else if notice != nil {
                ToolButton(symbol:.close,title:"Dismiss Transfer Notice",color:c.muted,action:action)
            }
        }.padding(.horizontal,floating ? 8 : 4).padding(.vertical,floating ? 8 : 0)
            .frame(height:floating ? nil : InterfaceGlyph.toolbarHitWidth)
            .background(noticeTint,in:RoundedRectangle(cornerRadius:4))
            .overlay { RoundedRectangle(cornerRadius:4).strokeBorder(floating ? Color.clear : noticeBorder,lineWidth:1).allowsHitTesting(false) }
            .overlay(alignment: .bottomLeading) {
                if !connectionIssue, let notice {
                    TimelineView(.periodic(from: .now, by: 1.0 / 30.0)) { _ in
                        let now = ProcessInfo.processInfo.systemUptime
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                Rectangle().fill(tone.opacity(0.12))
                                Rectangle().fill(tone).frame(width: geometry.size.width * CGFloat(notice.remainingFraction(at: now)))
                            }
                        }.frame(height: 2)
                            .accessibilityLabel("Time remaining")
                            .accessibilityValue("\(notice.remainingSeconds(at: now)) seconds")
                    }.clipShape(RoundedRectangle(cornerRadius: 1)).padding(.horizontal, 4)
                        .allowsHitTesting(false)
                }
            }
            .padding(.horizontal,floating ? 0 : WorkspaceToolbarLayout.toolbarInset)
            .frame(height:floating ? nil : CGFloat(ScriptsPanelLayout.headerHeight))
            .onHover(perform:hover)
    }
}

/// Shared floating-card placement. Padding is outside the card's width cap,
/// so the overlay proposes the remaining pane width to the card.
struct PortlaneFloatingNoticeStyle: ViewModifier {
    let c: Chrome
    let maximumWidth: CGFloat
    let scrollbarWidth: CGFloat
    var cornerRadius: CGFloat = 8

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: maximumWidth)
            .background(c.panel, in: RoundedRectangle(cornerRadius: cornerRadius))
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .overlay { RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(c.border, lineWidth: 1).allowsHitTesting(false) }
            .shadow(color: .black.opacity(c.light ? 0.16 : 0.32), radius: 8, x: 0, y: 3)
            .padding(.leading, WorkspaceToolbarLayout.floatingInset)
            .padding(.bottom, WorkspaceToolbarLayout.floatingInset)
            .padding(.top, WorkspaceToolbarLayout.floatingInset)
            .padding(.trailing, WorkspaceToolbarLayout.floatingTrailingInset(scrollbarWidth:scrollbarWidth))
    }
}

private struct TransferConflictSheet:View {
    let request:TransferConflict
    @State private var all=false
    private func details(_ entry:SFTPEntry)->String {
        let size=entry.size.map{ByteCountFormatter.string(fromByteCount:Int64(clamping:$0),countStyle:.file)} ?? "Unknown size"
        return size+" · "+(entry.modified.map{$0.formatted(date:.abbreviated,time:.shortened)} ?? "Unknown date")
    }
    var body:some View {
        VStack(alignment:.leading,spacing:PortlanePopupDesign.spacing){
            PortlanePopupHeader("File Already Exists")
            Text("A destination named \(request.existing.name) already exists.").fixedSize(horizontal:false,vertical:true)
            Text("Existing: "+details(request.existing)).font(.callout)
            Text("Incoming: "+details(request.incoming)).font(.callout)
            if !request.canOverwrite {Text("Safe overwrite is unavailable for this destination. Choose Keep Both or Skip.").font(.callout)}
            if request.multiple {Toggle("Apply to all remaining conflicts",isOn:$all)}
            PortlaneSurfaceDivider()
            HStack {
                Button("Cancel"){request.resolve(.cancel)}.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Skip"){request.resolve(.skip,all)}
                Button("Keep Both"){request.resolve(.keepBoth,all)}
                Button("Overwrite",role:.destructive){request.resolve(.overwrite,all)}.disabled(!request.canOverwrite)
            }
        }.padding(PortlanePopupDesign.padding).frame(width:480).buttonStyle(PortlaneButtonStyle(height:34))
        .interactiveDismissDisabled().onDisappear{request.resolve(.cancel)}
    }
}
