import Foundation
import AppKit
import SwiftUI
import Darwin
import CryptoKit
import Security
import PortlaneCore

/// Use the actual negotiated key from OpenSSH, never ssh-keyscan. The command
/// emits only the exact key the user accepted; StrictHostKeyChecking stays yes.
/// Advanced configurations fall back to OpenSSH's existing trust policy.
enum HostKeyVerification {
    static let userFile = URL(fileURLWithPath:NSHomeDirectory()).appendingPathComponent(".ssh/known_hosts")
    static let userFile2 = URL(fileURLWithPath:NSHomeDirectory()).appendingPathComponent(".ssh/known_hosts2")
    static let globals = [URL(fileURLWithPath:"/etc/ssh/ssh_known_hosts"),URL(fileURLWithPath:"/etc/ssh/ssh_known_hosts2")]
    static func read(_ url:URL) throws -> String {
        var st = stat()
        if lstat(url.path,&st) != 0 { if errno == ENOENT { return "" }; throw HostError.invalid("Cannot read trusted hosts.") }
        guard (st.st_mode & S_IFMT) == S_IFREG, st.st_size <= 16*1024*1024 else { throw HostError.invalid("Unsupported trusted hosts file.") }
        return try String(contentsOf:url,encoding:.utf8)
    }
    static func capture(_ executable:String,_ arguments:[String], timeout:Double = 3) throws -> (Int32,String) {
        let process=Process(), pipe=Pipe()
        process.executableURL=URL(fileURLWithPath:executable);process.arguments=arguments
        var env=ProcessInfo.processInfo.environment;env["LC_ALL"]="C";process.environment=env
        process.standardOutput=pipe;process.standardError=FileHandle.nullDevice;process.standardInput=FileHandle.nullDevice
        // Drain concurrently; a large known_hosts result must not deadlock.
        let reader=CaptureBuffer();let group=DispatchGroup()
        try process.run()
        group.enter();DispatchQueue.global().async { reader.data=pipe.fileHandleForReading.readDataToEndOfFile();group.leave() }
        let until=ProcessInfo.processInfo.systemUptime+timeout
        while process.isRunning && ProcessInfo.processInfo.systemUptime<until { Thread.sleep(forTimeInterval:0.01) }
        if process.isRunning { _=Darwin.kill(process.processIdentifier,SIGKILL);process.waitUntilExit();throw HostError.invalid("SSH configuration lookup timed out.") }
        guard group.wait(timeout:.now()+1) == .success else { throw HostError.invalid("SSH output did not close.") }
        return (process.terminationStatus,String(decoding:reader.data,as:UTF8.self))
    }
    private final class CaptureBuffer: @unchecked Sendable { var data=Data() }
    static func arguments(_ base:[String],helper:String,host:PortlaneCore.Host) -> [String] {
        // No override of custom trust sources, proxies, aliases, DNS trust,
        // certificate policies or IP checking. They retain native verification.
        guard host.jumpHost.isEmpty, !helper.contains("\n"), !helper.contains("\r"), !helper.contains("\""), !helper.contains("\\"), let (status, output)=try? capture("/usr/bin/ssh",["-G"]+base),status==0 else {return base}
        var config:[String:String]=[:]
        for line in output.split(separator:"\n") { let p=line.split(separator:" ",maxSplits:1);if p.count==2 {config[String(p[0])]=String(p[1])} }
        let files=config["userknownhostsfile"]?.split(separator:" ").map{(String($0) as NSString).expandingTildeInPath} ?? []
        let global=config["globalknownhostsfile"]?.split(separator:" ").map(String.init) ?? []
        guard files == [userFile.path,userFile2.path], global == globals.map(\.path),
              ["proxycommand","proxyjump","hostkeyalias","knownhostscommand","revokedhostkeys"].allSatisfy({config[$0]==nil || config[$0]=="none"}),
              ["no","false"].contains(config["verifyhostkeydns"] ?? ""),["no","false"].contains(config["checkhostip"] ?? ""),
              config["fingerprinthash"] == "SHA256" || config["fingerprinthash"] == "sha256",
              config["hostname"]?.lowercased() == host.address.lowercased(),config["port"] == String(host.port) else {return base}
        let hash=["yes","true"].contains(config["hashknownhosts"] ?? "") ? "hash" : "plain"
        let command="\""+helper.replacingOccurrences(of:"%",with:"%%")+"\" --portlane-host-key %I %H %t %K %f "+hash
        return ["-o","StrictHostKeyChecking=yes","-o","UpdateHostKeys=no","-o","KnownHostsCommand=\(command)"]+base
    }
    static func matches(_ endpoint:String, file:URL, text:String) throws -> Set<Int> {
        if text.isEmpty {return []}
        let (status,output)=try capture("/usr/bin/ssh-keygen",["-F",endpoint,"-f",file.path])
        guard status==0 || status==1 else {throw HostError.invalid("Unable to search trusted hosts.")}
        let lines=TrustedHosts.matchingLines(output)
        if status==0 && lines.isEmpty {throw HostError.invalid("Unable to identify trusted host entries.")}
        return lines
    }
    static func fingerprint(_ key:String)->String {
        guard let data=Data(base64Encoded:key) else{return "Unavailable"}
        return "SHA256:"+Data(SHA256.hash(data:data)).base64EncodedString().replacingOccurrences(of:"=",with:"")
    }
    static func hashedName(_ endpoint:String)throws->String {
        var salt=Data(count:20)
        let status=salt.withUnsafeMutableBytes{SecRandomCopyBytes(kSecRandomDefault,20,$0.baseAddress!)}
        guard status==errSecSuccess else{throw HostError.invalid("Cannot generate host-key salt.")}
        let mac=HMAC<Insecure.SHA1>.authenticationCode(for:Data(endpoint.lowercased().utf8),using:SymmetricKey(data:salt))
        return "|1|"+salt.base64EncodedString()+"|"+Data(mac).base64EncodedString()
    }
    static func save(_ replacement:String, expected:String) throws {
        let dir=userFile.deletingLastPathComponent()
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        // Serialize Portlane writers; never follow a lock symlink.
        let fd=open(dir.appendingPathComponent(".portlane-known-hosts.lock").path,O_RDWR|O_CREAT|O_NOFOLLOW|O_CLOEXEC,0o600)
        guard fd>=0 else{throw HostError.invalid("Cannot lock trusted hosts.")};defer{Darwin.close(fd)}
        guard flock(fd,LOCK_EX|LOCK_NB)==0 else{throw HostError.invalid("Trusted hosts are being updated. Reconnect and retry.")}
        guard try read(userFile)==expected else {throw HostError.invalid("Trusted hosts changed. Reconnect and retry.")}
        if !expected.isEmpty {try PrivateFile.write(Data(expected.utf8),to:dir.appendingPathComponent("known_hosts.portlane-backup"))}
        try PrivateFile.write(Data(replacement.utf8),to:userFile)
    }
    // The short-lived helper must not enqueue writes that disappear on exit,
    // nor append to an app-owned active chunk. Publish a private standalone event.
    private static func record(_ event:DiagnosticEvent,_ level:LogLevel) {
        let defaults=UserDefaults.standard
        guard defaults.bool(forKey:"diagnosticEnabled"),level.rawValue <= (defaults.object(forKey:"diagnosticLevel") as? Int ?? LogLevel.debug.rawValue) else{return}
        do {
            let dir=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Portlane/Diagnostics",isDirectory:true)
            try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            let now=Date().timeIntervalSince1970
            let name="events-\(Int(now/86400))-"+String(format:"%020.0f",now*1_000_000)+"-"+UUID().uuidString+".jsonl"
            let sessionID=ProcessInfo.processInfo.environment["PORTLANE_DIAGNOSTIC_SESSION"].flatMap(UUID.init(uuidString:))
            var data=try JSONEncoder().encode(DiagnosticRecord(level:level,event:event,sessionID:sessionID));data.append(10)
            try PrivateFile.write(data,to:dir.appendingPathComponent(name))
        } catch { /* Diagnostic failure must not change the SSH trust decision. */ }
    }
    static func selfTest() throws {
        guard let helper=Bundle.main.executableURL?.path else{throw HostError.invalid("Missing host-key helper.")}
        let host=PortlaneCore.Host(name:"Trust Test",address:"127.0.0.1",port:2222,username:"test",authentication:.password)
        let base=try host.arguments(savedPassword:true)
        let configured=arguments(base,helper:helper,host:host)
        guard configured.contains("StrictHostKeyChecking=yes"),configured.contains(where:{$0.hasPrefix("KnownHostsCommand=")}) else{throw HostError.invalid("Native OpenSSH standard trust configuration did not activate host-key verification.")}
        let (resolved,config)=try capture("/usr/bin/ssh",["-G"]+configured)
        guard resolved==0,config.contains("knownhostscommand"),config.contains("stricthostkeychecking true") || config.contains("stricthostkeychecking yes") else{throw HostError.invalid("OpenSSH did not resolve strict host-key verification.")}
        var template=Array("/tmp/portlane-keytest.XXXXXXXX".utf8CString)
        guard let path=template.withUnsafeMutableBufferPointer({p -> String? in guard let value=mkdtemp(p.baseAddress!) else{return nil};return String(cString:value)}) else{throw HostError.invalid("Cannot create host-key test directory.")}
        defer{try? FileManager.default.removeItem(atPath:path)}
        let keyPath=path+"/key"
        let (generated,_)=try capture("/usr/bin/ssh-keygen",["-q","-t","ed25519","-N","","-f",keyPath])
        guard generated==0 else{throw HostError.invalid("Cannot generate host-key test fixture.")}
        let fields=try String(contentsOfFile:keyPath+".pub",encoding:.utf8).split(whereSeparator:{$0.isWhitespace}).map(String.init)
        guard fields.count>=2,TrustedHosts.validKey(type:fields[0],key:fields[1]) else{throw HostError.invalid("Invalid host-key test fixture.")}
        let endpoint="[127.0.0.1]:2222", hashed=try hashedName(endpoint),file=URL(fileURLWithPath:path+"/known_hosts")
        let text="\(hashed) \(fields[0]) \(fields[1])\n"
        try PrivateFile.write(Data(text.utf8),to:file)
        let (fpStatus,fpText)=try capture("/usr/bin/ssh-keygen",["-lf",keyPath+".pub","-E","sha256"])
        guard try matches(endpoint,file:file,text:text)==[1],fpStatus==0,fpText.contains(fingerprint(fields[1])) else{throw HostError.invalid("OpenSSH host-key hash or fingerprint compatibility check failed.")}
        print("OpenSSH host-key configuration, hashed lookup and fingerprint self-test passed.")
    }
    @MainActor static func run(_ args:[String]) -> Int32 {
        guard args.count==6, ["hash","plain"].contains(args[5]) else{return 1}
        let (reason,endpoint,type,key,fp)=(args[0],args[1],args[2],args[3],args[4])
        if reason=="ORDER" {return 0}
        guard reason=="HOSTNAME" else{return 0}
        // Native certificate validation remains authoritative. No synthesized CA records.
        guard TrustedHosts.validEndpoint(endpoint),TrustedHosts.validKey(type:type,key:key),fp==fingerprint(key) else{return 0}
        do {
            let original=try read(userFile)
            let ids=try matches(endpoint,file:userFile,text:original)
            let records=TrustedHosts.entries(original).filter{ids.contains($0.line)}
            guard Set(records.map(\.line)) == ids else{return 1}
            if records.contains(where:{!$0.editable || ($0.type==type && $0.key==key)}) {return 0}
            var secondary: [URL:String] = [:]
            for file in [userFile2]+globals {
                let text=try read(file);if try !matches(endpoint,file:file,text:text).isEmpty {return 0}
                secondary[file] = text
            }
            let previous=records.map{ "\($0.type): \(fingerprint($0.key))" }
            let aliases=TrustedHosts.entries(original).filter{!ids.contains($0.line) && $0.key==key && $0.type==type}.prefix(50).map{$0.hosts.hasPrefix("|1|") ? "Hashed Host — Line \($0.line)":$0.hosts}
            if !previous.isEmpty {record(.sshHostKeyChanged,.warning)}
            let decision=HostKeyDialog.request(endpoint:endpoint,type:type,fingerprint:fp,previous:previous,aliases:aliases)
            guard decision != .reject else {record(.sshHostKeyRejected,.warning);return 1}
            // Recheck the source after the user reviewed it, even for temporary trust.
            guard try read(userFile)==original else{return 1}
            for (file,text) in secondary {guard try read(file)==text else{return 1}}
            if decision == .accept {
                let shouldHash = args[5] == "hash" || records.contains(where:{$0.hosts.hasPrefix("|1|")})
                let storedName = shouldHash ? try hashedName(endpoint) : endpoint
                try save(TrustedHosts.replacing(original,endpoint:endpoint,matches:ids,type:type,key:key,storedName:storedName),expected:original)
            }
            FileHandle.standardOutput.write(Data("\(endpoint) \(type) \(key)\n".utf8))
            return 0
        } catch {
            record(.sshHostKeyRejected,.error)
            FileHandle.standardError.write(Data("Portlane: unable to safely update or verify trusted hosts.\n".utf8));return 1
        }
    }
}

private enum HostKeyDecision {case reject,once,accept}
@MainActor private enum HostKeyDialog {
    static func request(endpoint:String,type:String,fingerprint:String,previous:[String],aliases:[String])->HostKeyDecision {
        let app=NSApplication.shared;app.setActivationPolicy(.accessory)
        let parent=getppid();guard parent>1 else{return .reject}
        let defaults=UserDefaults.standard, light=InterfaceThemePreference.isLight(defaults:defaults)
        let accent=defaults.string(forKey:"accentColor") ?? "54DFBB"
        let panel=NSPanel(contentRect:NSRect(x:0,y:0,width:550,height:380),styleMask:[.titled],backing:.buffered,defer:false)
        panel.title="Portlane — SSH";panel.isReleasedWhenClosed=false;panel.hidesOnDeactivate=false;panel.appearance=NSAppearance(named:light ? .aqua:.darkAqua)
        var result=HostKeyDecision.reject
        let palette = InterfacePalette(light: light)
        panel.backgroundColor = palette.nativeGray(palette.panel)
        let root=HostKeyDecisionView(endpoint:endpoint,type:type,fingerprint:fingerprint,previous:previous,aliases:aliases,accent:accent){decision in result=decision;app.stopModal(withCode:.OK)}
        let hosting=NSHostingView(rootView:root);panel.contentView=hosting;panel.setContentSize(hosting.fittingSize);panel.center();app.activate(ignoringOtherApps:true);panel.makeKeyAndOrderFront(nil)
        let watch=Timer(timeInterval:0.25,repeats:true){_ in if getppid() != parent {MainActor.assumeIsolated{app.stopModal(withCode:.cancel)}}}
        RunLoop.main.add(watch,forMode:.modalPanel);let response=app.runModal(for:panel);watch.invalidate();panel.orderOut(nil);panel.contentView=nil;panel.close()
        return response == .OK && getppid()==parent ? result:.reject
    }
}
private struct HostKeyDecisionView:View {
    let endpoint:String;let type:String;let fingerprint:String;let previous:[String];let aliases:[String];let accent:String;let complete:(HostKeyDecision)->Void
    @State private var verified=false
    var body:some View {
        VStack(alignment:.leading,spacing:14){
            HStack(spacing:12){
                if previous.isEmpty, let url=Bundle.main.url(forResource:"Onyx",withExtension:"png"),let image=NSImage(contentsOf:url){Image(nsImage:image).resizable().frame(width:48,height:48).accessibilityHidden(true)}
                else {PortlaneIcon(glyph: previous.isEmpty ? .shield : .warningShield, color: previous.isEmpty ? .secondary : .red, size: 30)}
                Text(previous.isEmpty ? "Verify SSH Server":"Host Key Changed").font(.title2.weight(.semibold))
            }
            Text(endpoint).font(.headline).textSelection(.enabled)
            Text(previous.isEmpty ? "The server has not been trusted before. Verify its fingerprint using a trusted source.":"The server identity differs from a previously trusted key. This may indicate a server reinstall or a man-in-the-middle attack.").fixedSize(horizontal:false,vertical:true)
            if !previous.isEmpty {Text("Previously Trusted Fingerprints").font(.headline);ScrollView{Text(previous.joined(separator:"\n")).font(.system(.caption,design:.monospaced)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}.frame(height:min(CGFloat(previous.count*34),100))}
            Text("New Fingerprint — \(type)").font(.headline)
            Text(fingerprint).font(.system(.callout,design:.monospaced)).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
            Button("Copy Fingerprint"){NSPasteboard.general.clearContents();NSPasteboard.general.setString(fingerprint,forType:.string)}
            if !aliases.isEmpty {DisclosureGroup("Other Addresses With This Key"){ScrollView{Text(aliases.joined(separator:"\n")).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}.frame(height:80)}}
            Toggle("I Have Verified the New Fingerprint",isOn:$verified).toggleStyle(PortlaneCheckboxStyle())
            Text("Accept Once trusts this key only during this connection. Accept saves the verified key.").font(.caption).foregroundStyle(.secondary)
            Divider()
            HStack(spacing:10){Button("Reject"){complete(.reject)}.buttonStyle(PortlaneButtonStyle(height:FormMetrics.height,minWidth:112)).keyboardShortcut(.cancelAction);Spacer();Button("Accept Once"){complete(.once)}.buttonStyle(PortlaneButtonStyle(height:FormMetrics.height,minWidth:112)).disabled(!verified);Button(previous.isEmpty ? "Accept":"Accept New Key"){complete(.accept)}.buttonStyle(PortlaneButtonStyle(height:FormMetrics.height,minWidth:112,accent:uiColor(accent))).disabled(!verified)}
        }.buttonStyle(PortlaneButtonStyle(height:34)).padding(22).frame(width:550).fixedSize(horizontal:false,vertical:true).portlaneWindowSurface().onExitCommand{complete(.reject)}
    }
}
