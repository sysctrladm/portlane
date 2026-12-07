import SwiftUI
import Combine
import AppKit
import PortlaneCore
import UniformTypeIdentifiers

final class Diagnostics {
    static let shared = Diagnostics()
    private let queue = DispatchQueue(label:"com.portlane.diagnostics")
    private let store = DiagnosticStore(directory: FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Portlane/Diagnostics",isDirectory:true))
    private let errorLock = NSLock()
    private var writeError = false
    var failed: Bool { errorLock.lock(); defer {errorLock.unlock()}; return writeError }
    func record(_ event: DiagnosticEvent, _ level: LogLevel = .info, code: Int? = nil) {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey:"diagnosticEnabled"), level.rawValue <= (defaults.object(forKey:"diagnosticLevel") as? Int ?? LogLevel.debug.rawValue) else { return }
        let record = DiagnosticRecord(level:level,event:event,code:code)
        queue.async { do { try self.store.append(record); self.errorLock.lock(); self.writeError=false; self.errorLock.unlock() } catch { self.errorLock.lock(); self.writeError=true; self.errorLock.unlock() } }
    }
    func prune(){queue.async{_ = self.store.records(limit:0)}}
    func records(limit: Int = 2000) -> [DiagnosticRecord] { queue.sync { store.records(limit:limit) } }
    func clear() throws { try queue.sync { try store.clear() } }
    func export(_ records: [DiagnosticRecord], to url: URL) throws {
        let fm = FileManager.default
        let directory = fm.temporaryDirectory.appendingPathComponent("portlane-report-"+UUID().uuidString,isDirectory:true)
        try fm.createDirectory(at:directory,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700]); defer { try? fm.removeItem(at:directory) }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted,.sortedKeys]; encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(records).write(to:directory.appendingPathComponent("session-events.json"))
        try encoder.encode(records.filter { $0.level == .error || $0.level == .warning }).write(to:directory.appendingPathComponent("recent-errors.json"))
        let text = records.map { Self.line($0) }.joined(separator:"\n")
        try Data(text.utf8).write(to:directory.appendingPathComponent("portlane.log"))
        #if arch(arm64)
        let architecture = "arm64"
        #else
        let architecture = "x86_64"
        #endif
        let system = ["version":Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "0.2.4", "macOS":ProcessInfo.processInfo.operatingSystemVersionString,"architecture":architecture]
        try encoder.encode(system).write(to:directory.appendingPathComponent("system-info.json"))
        try Data("Portlane diagnostic report. \(records.count) structured events. No credentials, endpoints, terminal output, commands or file names are collected.\n".utf8).write(to:directory.appendingPathComponent("report-summary.txt"))
        let temporary = directory.deletingLastPathComponent().appendingPathComponent(UUID().uuidString+".zip")
        defer { try? fm.removeItem(at:temporary) }
        let process = Process(); process.executableURL=URL(fileURLWithPath:"/usr/bin/ditto");process.arguments=["-c","-k",directory.path,temporary.path];process.standardError=FileHandle.nullDevice
        try process.run();process.waitUntilExit();guard process.terminationStatus==0 else {throw HostError.invalid("Could not create diagnostic ZIP.")}
        try PrivateFile.write(Data(contentsOf:temporary),to:url)
    }
    static func line(_ r: DiagnosticRecord) -> String { "\(ISO8601DateFormatter().string(from:r.date))  \(r.level.title.uppercased())  \(r.event.component)  \(r.event.rawValue)" + (r.code.map { " (code \($0))" } ?? "") }
}
struct DiagnosticsPreferences: View {
    @AppStorage("diagnosticEnabled") private var enabled=false
    @AppStorage("diagnosticLevel") private var level=LogLevel.debug.rawValue
    @State private var showing=false
    @State private var clearing=false
    @State private var notice:String?
    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            Text("Record structured troubleshooting events locally. No automatic uploads.").foregroundStyle(.secondary)
            Toggle("Enable Diagnostic Logging",isOn:$enabled).toggleStyle(PortlaneCheckboxStyle())
                .onChange(of:enabled){_,value in if value { Diagnostics.shared.record(.loggingEnabled) }}
            FormRow("Log Level") { FormChoice(title:"Log Level",selection:$level,options:LogLevel.allCases.map{($0.rawValue,$0.title)}) }.disabled(!enabled)
            Text("Retention: 7 days · Maximum storage: 50 MB").font(.caption).foregroundStyle(.secondary)
            Text("Passwords, private keys, terminal input/output, hostnames, usernames and file paths are never recorded.").font(.caption).foregroundStyle(.secondary)
            HStack { Button("View Logs / Export…"){showing=true};Button("Clear Logs…"){clearing=true} }
            if let notice { Text(notice).font(.caption).foregroundStyle(.red) }
        }
        .sheet(isPresented:$showing){DiagnosticLogViewer()}
        .sheet(isPresented:$clearing){PortlaneConfirmationDialog(title:"Clear Logs?",message:"Delete all local diagnostic records?",confirmTitle:"Clear",destructive:true,cancel:{clearing=false},confirm:{clearing=false;do{try Diagnostics.shared.clear();notice=nil}catch{notice="Could not clear diagnostic logs."}})}
    }
}
struct DiagnosticLogViewer: View {
    @Environment(\.dismiss) private var dismiss
    @State private var records:[DiagnosticRecord]=[]
    @State private var filter=""
    @State private var component="All components"
    @State private var severity="All levels"
    @State private var notice:String?
    @State private var snapshot:[DiagnosticRecord]?=nil
    private let timer=Timer.publish(every:2,on:.main,in:.common).autoconnect()
    private var filtered:[DiagnosticRecord]{(snapshot ?? records).filter{r in (component=="All components" || r.event.component==component) && (severity=="All levels" || severity==r.level.title) && (filter.isEmpty || Diagnostics.line(r).localizedCaseInsensitiveContains(filter))}}
    var body:some View {
        VStack(alignment:.leading,spacing:12){
            Text("Portlane Diagnostics").font(.title2.weight(.semibold))
            TextField("Filter Logs…",text:$filter).portlaneField()
            HStack { FormChoice(title:"Component",selection:$component,options:(["All components","Application","SSH","Serial","SFTP","Keychain","Terminal","Workspace"]).map{($0,$0 == "All components" ? "All Components" : $0)});FormChoice(title:"Severity",selection:$severity,options:(["All levels"]+LogLevel.allCases.map(\.title)).map{($0,$0 == "All levels" ? "All Levels" : $0)}) }
            ScrollView { LazyVStack(alignment:.leading,spacing:4){ForEach(Array(filtered.enumerated()),id:\.offset){_,r in Text(Diagnostics.line(r)).font(.system(size:11,design:.monospaced)).textSelection(.enabled).foregroundStyle(r.level == .error ? Color.red : .primary).frame(maxWidth:.infinity,alignment:.leading)}}.padding(8)}.background(Color.primary.opacity(0.04))
            Text("\(filtered.count) events · Most recent 2,000 records. Export contains exactly the filtered preview.").font(.caption).foregroundStyle(.secondary)
            if Diagnostics.shared.failed { Text("A diagnostic write failed; verify local storage permissions.").foregroundStyle(.red).font(.caption) }
            if let notice {Text(notice).font(.caption).foregroundStyle(.secondary)}
            HStack{Button("Copy"){NSPasteboard.general.clearContents();NSPasteboard.general.setString(filtered.map{Diagnostics.line($0)}.joined(separator:"\n"),forType:.string)};Button("Export ZIP…",action:export).disabled(filtered.isEmpty);Spacer();Button("Close"){dismiss()}}
        }.padding(20).frame(width:720,height:500).buttonStyle(PortlaneButtonStyle(height:34)).onAppear{records=Diagnostics.shared.records()}.onReceive(timer){_ in if snapshot==nil { records=Diagnostics.shared.records() }}
    }
    private func export(){snapshot=records;defer{snapshot=nil};let data=filtered;let panel=NSSavePanel();panel.nameFieldStringValue="Portlane-Diagnostics.zip";panel.allowedContentTypes=[.zip];if panel.runModal() == .OK,let url=panel.url{do{try Diagnostics.shared.export(data,to:url);notice="Diagnostic report exported."}catch{notice="Could not export diagnostic report."}}}
}
