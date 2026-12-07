import SwiftUI
import AppKit
import UniformTypeIdentifiers
import PortlaneCore

struct HostEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var host: PortlaneCore.Host
    let original: PortlaneCore.Host
    let folders: [String]
    let save: (PortlaneCore.Host) throws -> Void
    let test: (PortlaneCore.Host, String?) -> Void
    @State private var password = ""
    @State private var remember = false
    @State private var hadPassword = false
    @State private var message: String?
    init(host: PortlaneCore.Host, folders: [String], save: @escaping (PortlaneCore.Host) throws -> Void, test: @escaping (PortlaneCore.Host, String?) -> Void) {
        original = host; self.folders = folders; self.save = save; self.test = test
        var draft = host
        if draft.authentication == nil { draft.authentication = draft.identityFile.isEmpty ? .password : .key }
        _host = State(initialValue:draft)
    }
    private var auth: Binding<Authentication> { Binding(get:{host.authMode},set:{host.authentication=$0}) }
    private var eligible: Bool { host.authMode == .password && !host.username.trimmingCharacters(in:.whitespaces).isEmpty && host.jumpHost.isEmpty }
    private var canKeep: Bool { hadPassword && original.credentialAccount == host.credentialAccount }
    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            Text(original.name.isEmpty ? "New SSH Host" : "Edit SSH Host").font(.title2.weight(.semibold))
            Form {
                Section("Connection") {
                    TextField("Display name",text:$host.name)
                    TextField("Hostname / IP",text:$host.address)
                    TextField("Port",value:$host.port,format:.number.grouping(.never))
                    TextField("Username",text:$host.username)
                    HStack { TextField("Folder",text:$host.folder); Menu { Button("Root"){host.folder=""}; ForEach(folders.sorted(),id:\.self){f in Button(f){host.folder=f}} } label: { Image(systemName:"folder") }.frame(width:40) }
                }
                Section("Authentication") {
                    Picker("Method",selection:auth) { ForEach(Authentication.allCases){method in Text(method.title).tag(method)} }
                    if host.authMode == .password {
                        SecureField(canKeep ? "Password (saved; enter to replace)" : "Password",text:$password)
                        Toggle("Save password in macOS Keychain",isOn:$remember).disabled(!eligible)
                        Text(eligible ? "Saved passwords are used automatically for direct password authentication. Leave blank to use the terminal prompt." : "Automatic password entry requires a username and a direct connection. For jump hosts, enter passwords interactively.").font(.caption).foregroundStyle(.secondary)
                    } else if host.authMode == .key || host.authMode == .automatic {
                        HStack { TextField("Identity file",text:$host.identityFile); Button("Choose…",action:chooseKey) }
                        Text("OpenSSH prompts for key passphrases. Automatic mode also uses your SSH configuration.").font(.caption).foregroundStyle(.secondary)
                    } else { Text("Use identities from the system SSH agent. The agent must already be available to Portlane.").font(.caption).foregroundStyle(.secondary) }
                }
                Section("Advanced") { TextField("Jump host (optional)",text:$host.jumpHost) }
                Section("Terminal appearance") {
                    Picker("Theme",selection:Binding(get:{host.terminalTheme ?? "Default"},set:{host.terminalTheme=$0 == "Default" ? nil:$0})){Text("Default").tag("Default");ForEach(TerminalPalette.all){Text($0.name).tag($0.name)}}
                    Picker("Font",selection:Binding(get:{host.terminalFont ?? "Default"},set:{host.terminalFont=$0 == "Default" ? nil:$0})){Text("Default").tag("Default");ForEach(AppAppearance.fonts,id:\.self){Text($0).tag($0)}}
                    Picker("Font size",selection:Binding(get:{host.terminalFontSize ?? 0},set:{host.terminalFontSize=$0 == 0 ? nil:$0})){Text("Default").tag(0.0);ForEach(10...24,id:\.self){Text("\($0) pt").tag(Double($0))}}
                }
            }.formStyle(.grouped).scrollContentBackground(.hidden)
            if let message { Text(message).font(.caption).foregroundStyle(.red).fixedSize(horizontal:false,vertical:true) }
            HStack {
                Button("Test Connection",action:testConnection).help("Open a test tab and run the remote command true; for network appliances use a regular SSH session.")
                Spacer(); Button("Cancel"){dismiss()}.keyboardShortcut(.cancelAction)
                Button("Save Host",action:saveHost).keyboardShortcut(.defaultAction)
            }
        }.padding(22).frame(width:560,height:670).buttonStyle(PortlaneButtonStyle())
        .onAppear { hadPassword = Credentials.exists(original); remember = hadPassword }
    }
    private func chooseKey() {
        let p = NSOpenPanel(); p.canChooseFiles=true; p.canChooseDirectories=false; p.allowsMultipleSelection=false; p.showsHiddenFiles=true
        if p.runModal() == .OK, let u=p.url { host.identityFile=u.path }
    }
    private func normalized() throws -> PortlaneCore.Host {
        var h = host
        h.name=h.name.trimmingCharacters(in:.whitespacesAndNewlines); h.address=h.address.trimmingCharacters(in:.whitespacesAndNewlines)
        h.username=h.username.trimmingCharacters(in:.whitespacesAndNewlines); h.jumpHost=h.jumpHost.trimmingCharacters(in:.whitespacesAndNewlines)
        h.folder=h.folder.split(separator:"/").map{$0.trimmingCharacters(in:.whitespaces)}.filter{!$0.isEmpty}.joined(separator:"/")
        try h.validate()
        if h.authMode == .key && h.identityFile.isEmpty { throw HostError.invalid("Choose an SSH private key file.") }
        return h
    }
    private func testConnection() {
        do {
            let h = try normalized()
            let temporary = h.passwordPrompt != nil && !password.isEmpty ? password : nil
            test(h,temporary); password=""; dismiss()
        } catch { message=error.localizedDescription }
    }
    private func saveHost() {
        do {
            let h = try normalized()
            let shouldSave = h.passwordPrompt != nil && remember
            if shouldSave && password.isEmpty && !Credentials.exists(h) { throw HostError.invalid("Enter a password to save in Keychain, or turn off password saving.") }
            try save(h)
            do {
                if shouldSave && !password.isEmpty { try Credentials.save(password,for:h) }
                if !shouldSave { try Credentials.remove(h) }
                if original.credentialAccount != h.credentialAccount { try Credentials.remove(original) }
            } catch { message="Host saved, but the Keychain update failed: \(error.localizedDescription)"; return }
            password=""; dismiss()
        } catch { message=error.localizedDescription }
    }
}
struct SettingsView: View {
    @ObservedObject var state:AppState
    @AppStorage("lightTheme") private var light = false
    @AppStorage("fontSize") private var fontSize = 14.0
    @AppStorage("sidebarVisible") private var sidebar = true
    @AppStorage("accentColor") private var accent = "54DFBB"
    @AppStorage("dockIcon") private var dockIcon = "Command Key"
    @AppStorage("sftpLocalDirectory") private var localDirectory = NSHomeDirectory()
    @AppStorage("sftpHidden") private var sftpHidden = false
    @AppStorage("sidebarWidth") private var width = 230.0
    @State private var section = "General"
    @State private var format = HostFormat.json
    @State private var incoming:Workspace?
    @State private var preview = false
    @State private var replace = false
    @State private var notice:String?
    @State private var selectedFolder = "All hosts"
    private let sections = [("General","gearshape"),("Appearance","paintbrush"),("Terminal","terminal"),("Connections","network"),("SFTP","folder"),("Import & Export","arrow.left.arrow.right"),("Keyboard Shortcuts","keyboard"),("About","info.circle")]
    var body:some View {
        HStack(spacing:0){VStack(alignment:.leading,spacing:3){ForEach(sections,id:\.0){item in Button{section=item.0}label:{HStack(spacing:9){Image(systemName:item.1).frame(width:18);Text(item.0);Spacer()}.padding(.horizontal,10).frame(height:31).background(section==item.0 ? Color.primary.opacity(0.10):Color.clear,in:RoundedRectangle(cornerRadius:5)).contentShape(Rectangle())}.buttonStyle(.plain)};Spacer()}.padding(10).frame(width:185).background(Color.primary.opacity(0.035));Divider();ScrollView{VStack(alignment:.leading,spacing:15){Text(section).font(.title2.weight(.semibold));settingsContent}.padding(22).frame(maxWidth:.infinity,alignment:.leading)}}.frame(width:740,height:530).buttonStyle(PortlaneButtonStyle()).preferredColorScheme(light ? .light:.dark)
        .alert("Portlane",isPresented:Binding(get:{notice != nil},set:{if !$0{notice=nil}})){Button("OK"){notice=nil}} message:{Text(notice ?? "")}
        .sheet(isPresented:$preview){if let data=incoming{VStack(alignment:.leading,spacing:12){Text("Review Imported Hosts").font(.title2);Text("\(data.hosts.count) hosts · \(data.folders.count) folders").foregroundStyle(.secondary);List(data.hosts){h in HStack{VStack(alignment:.leading){Text(h.name);Text(h.fingerprint).font(.caption).foregroundStyle(.secondary)};Spacer();if state.workspace.hosts.contains(where:{$0.fingerprint==h.fingerprint}){Text("Duplicate").font(.caption).foregroundStyle(.secondary)}}};Toggle("Replace existing matching connections",isOn:$replace);Text("Duplicates match username, address and port. Otherwise existing hosts are kept. No passwords or private key contents are imported.").font(.caption).foregroundStyle(.secondary);HStack{Spacer();Button("Cancel"){preview=false};Button("Import"){state.persist(Transfer.merge(state.workspace,incoming:data,replace:replace));preview=false}.keyboardShortcut(.defaultAction)}}.padding(20).frame(width:520,height:420)}}
    }
    @ViewBuilder var settingsContent:some View {
        switch section {
        case "General":
            Toggle("Show sidebar",isOn:$sidebar);Picker("Workspace sorting",selection:$state.sortMode){ForEach(["Name (A–Z)","Name (Z–A)","Date added (newest)","Date added (oldest)","Recently opened","Manual"],id:\.self){Text($0).tag($0)}};HStack{Text("Sidebar width");Slider(value:$width,in:175...420);Text("\(Int(width)) pt").monospacedDigit()};Divider();Text("Local workspace").font(.headline);Text("Saved connections and scripts are stored in ~/Library/Application Support/Portlane. No account, AI service or cloud synchronization.").font(.callout).foregroundStyle(.secondary);Button("Open Data Folder"){NSWorkspace.shared.open(FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Portlane"))}
        case "Appearance":
            Picker("Interface theme",selection:$light){Text("Dark").tag(false);Text("Light").tag(true)}.pickerStyle(.segmented);Text("Graphite & Mint").font(.headline);Text("Neutral graphite surfaces, muted sage folders and a restrained accent.").font(.callout).foregroundStyle(.secondary)
            Picker("Accent color",selection:$accent){ForEach(AppAppearance.accents,id:\.1){item in Label(item.0,systemImage:"circle.fill").foregroundStyle(uiColor(item.1)).tag(item.1)}}
            Picker("Dock icon",selection:$dockIcon){ForEach(AppAppearance.icons,id:\.0){item in Text(item.0).tag(item.0)}}.onChange(of:dockIcon){_,value in AppAppearance.applyIcon(value)}
            Text("The Finder icon remains Command Key. The Dock icon changes immediately.").font(.caption).foregroundStyle(.secondary)
        case "Terminal":
            TerminalPreferences()
        case "SFTP":
            TextField("Default local directory",text:$localDirectory);Button("Choose Folder…"){let panel=NSOpenPanel();panel.canChooseDirectories=true;panel.canChooseFiles=false;if panel.runModal() == .OK,let url=panel.url{localDirectory=url.path}};Toggle("Show hidden files",isOn:$sftpHidden);Text("Transfers never overwrite an existing destination. Remote deletion is permanent and limited to files and empty folders.").font(.callout).foregroundStyle(.secondary)
        case "Connections":
            Text("System OpenSSH").font(.headline);Text("Portlane uses /usr/bin/ssh for terminal and SFTP subsystem sessions. Host keys must be verified at first connection. Passwords may be saved in macOS Keychain for direct password authentication. Other prompts and key passphrases are entered interactively. Automatic password mode uses explicit host settings rather than ~/.ssh/config.").foregroundStyle(.secondary);Divider();Text("SSH configuration").font(.headline);Text("Your existing ~/.ssh/config and agent are available to OpenSSH. Advanced options, including port forwarding, can be configured there. Only trust configurations you control.").foregroundStyle(.secondary)
        case "Import & Export":
            Text("Transfer or back up your saved connections.").foregroundStyle(.secondary);Picker("Format",selection:$format){ForEach(HostFormat.allCases){f in Text(f.rawValue).tag(f)}};Divider();Text("Import hosts").font(.headline);HStack{VStack(alignment:.leading,spacing:4){Text("Import from a file");Text("Review hosts and duplicates before saving.").font(.caption).foregroundStyle(.secondary)};Spacer();Button("Choose File…",action:importHosts)};if format == .ssh{Text("Imports literal Host entries and basic connection fields only. Include, Match, wildcard defaults and commands are not evaluated.").font(.caption).foregroundStyle(.secondary)};Divider();Text("Export hosts").font(.headline);Picker("Scope",selection:$selectedFolder){Text("All hosts").tag("All hosts");ForEach(Array(Set(state.workspace.folders+state.workspace.hosts.map(\.folder).filter{!$0.isEmpty})).sorted(),id:\.self){f in Text(f).tag(f)}};HStack{Text("\(exportWorkspace.hosts.count) hosts").foregroundStyle(.secondary);Spacer();Button("Export…",action:exportHosts)};Text(format == .json ? "JSON preserves folders and connection metadata. Passwords and private key contents are excluded." : "CSV and OpenSSH are interchange formats. Empty folders and some metadata may be lost. No passwords or private key contents are exported.").font(.caption).foregroundStyle(.secondary)
        case "Keyboard Shortcuts":
            ForEach([("Quick Connect","⌘ K"),("SFTP Upload","⌘ ⇧ U"),("SFTP Download","⌘ ⇧ J"),("Show / hide sidebar","⌘ B"),("New local terminal","⌘ T"),("Close terminal tab","⌘ W"),("Split left / right","⌘ D"),("Split top / bottom","⌘ ⇧ D"),("Settings","⌘ ,")],id:\.0){item in HStack{Text(item.0);Spacer();Text(item.1).font(.system(.body,design:.monospaced)).foregroundStyle(.secondary)};Divider()}
        default:
            HStack(spacing:14){Image(nsImage:NSApplication.shared.applicationIconImage).resizable().frame(width:64,height:64);VStack(alignment:.leading){Text("Portlane").font(.title);Text("Version 0.1.2 · Development preview").foregroundStyle(.secondary)}};Text("Your servers. One workspace.");Text("Native macOS SSH client using SwiftTerm and system OpenSSH. No AI, telemetry or mandatory account.").foregroundStyle(.secondary);Link("SwiftTerm project and license",destination:URL(string:"https://github.com/migueldeicaza/SwiftTerm")!)
        }
    }
    var exportWorkspace:Workspace { if selectedFolder == "All hosts" {return state.workspace};return Workspace(hosts:state.workspace.hosts.filter{$0.folder==selectedFolder || $0.folder.hasPrefix(selectedFolder+"/")},folders:state.workspace.folders.filter{$0==selectedFolder || $0.hasPrefix(selectedFolder+"/")}) }
    func importHosts(){let p=NSOpenPanel();p.canChooseFiles=true;p.canChooseDirectories=false;p.allowsMultipleSelection=false;p.showsHiddenFiles=true;if p.runModal() == .OK,let url=p.url{do{let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0;guard size<10_000_000 else{throw HostError.invalid("Import file exceeds 10 MB.")};incoming=try Transfer.decode(Data(contentsOf:url),format:format);replace=false;preview=true}catch{notice=error.localizedDescription}}}
    func exportHosts(){let p=NSSavePanel();p.nameFieldStringValue="portlane-hosts.\(format.ext)";if let type=UTType(filenameExtension:format.ext){p.allowedContentTypes=[type]};if p.runModal() == .OK,let url=p.url{do{try Transfer.encode(exportWorkspace,format:format).write(to:url,options:.atomic)}catch{notice=error.localizedDescription}}}
}
