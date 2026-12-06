import SwiftUI
import PortlaneCore
import AppKit

struct Chrome {
    let light: Bool
    var terminal: Color { Color(white:light ? 0.98 : 0.067) }
    var panel: Color { Color(white:light ? 0.94 : 0.086) }
    var border: Color { Color(white:light ? 0.83 : 0.18) }
    var text: Color { Color(white:light ? 0.16 : 0.84) }
    var muted: Color { Color(white:light ? 0.38 : 0.54) }
    var selection: Color { Color(white:light ? 0.88 : 0.14) }
    var green: Color { light ? Color(red:0.10,green:0.47,blue:0.25) : Color(red:0.26,green:0.79,blue:0.48) }
    var amber: Color { light ? Color(red:0.56,green:0.35,blue:0.05) : Color(red:0.85,green:0.64,blue:0.30) }
}
struct ToolButton: View {
    let symbol:String; let title:String; var color:Color = .secondary; var action:()->Void
    @State private var hover = false
    var body: some View { Button(action:action) { Image(systemName:symbol).font(.system(size:13,weight:.medium)).rotationEffect(.degrees(symbol == "powerplug" ? -90 : 0)).foregroundStyle(color).frame(width:30,height:28).background(hover ? Color.primary.opacity(0.08):Color.clear,in:RoundedRectangle(cornerRadius:4)) }.buttonStyle(.plain).help(title).accessibilityLabel(title).onHover{hover=$0} }
}
struct WorkspaceView: View {
    @ObservedObject var state:AppState
    @AppStorage("sidebarVisible") private var sidebar = true
    @AppStorage("sidebarWidth") private var sidebarWidth = 230.0
    @AppStorage("lightTheme") private var light = false
    @AppStorage("fontSize") private var fontSize = 14.0
    @State private var resizeStart:Double?
    @State private var folderName = ""
    @State private var snippetName = ""
    @State private var snippetText = ""
    @State private var confirmHost:PortlaneCore.Host?
    @State private var confirmFolder:String?
    @State private var confirmSnippet:Snippet?
    @State private var pendingCommand: String?
    @State private var pendingSession: Session?
    private var c:Chrome { Chrome(light:light) }
    var body: some View {
        workspaceDialogs
            .onReceive(NotificationCenter.default.publisher(for:NSWindow.didUpdateNotification)){ note in if let window=note.object as? NSWindow {state.trackFocus(window)} }
            .onChange(of:light){_,_ in state.applyAppearance()}
            .onChange(of:fontSize){_,_ in state.applyAppearance()}
    }
    private var workspaceLayout: some View {
        VStack(spacing:0) {
            HStack(spacing:0) {
                if sidebar {
                    sidebarView.frame(width:sidebarWidth)
                    Rectangle().fill(c.border).frame(width:1).overlay { Color.clear.frame(width:7).contentShape(Rectangle()).gesture(DragGesture(coordinateSpace:.global).onChanged { v in if resizeStart == nil { resizeStart = sidebarWidth }; sidebarWidth = min(420,max(175,(resizeStart ?? sidebarWidth)+Double(v.translation.width))) }.onEnded{_ in resizeStart=nil}) }.zIndex(2)
                }
                VStack(spacing:0) {
                    if state.panes.count == 2 {
                        if state.vertical { HSplitView { pane(state.panes[0]).frame(minWidth:210); pane(state.panes[1]).frame(minWidth:210) } }
                        else { VSplitView { pane(state.panes[0]).frame(minHeight:140); pane(state.panes[1]).frame(minHeight:140) } }
                    } else if let p = state.panes.first { pane(p) }
                    composerView
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            }
            HStack(spacing:6) {
                ToolButton(symbol:"sidebar.left",title:sidebar ? "Hide sidebar (⌘B)":"Show sidebar (⌘B)",color:c.muted){sidebar.toggle()}
                Text("⌘B").font(.system(size:10)).foregroundStyle(c.muted)
                Spacer()
                Text("\(state.panes.flatMap(\.sessions).count) sessions").font(.system(size:10)).foregroundStyle(c.muted)
                Rectangle().fill(c.border).frame(width:1,height:12)
                Text("UTF-8").font(.system(size:10)).foregroundStyle(c.muted).padding(.trailing,10)
            }.frame(height:23).background(c.panel).overlay(alignment:.top){c.border.frame(height:1)}
        }.background(c.terminal).foregroundStyle(c.text).preferredColorScheme(light ? .light:.dark)
        .frame(minWidth:750,minHeight:480)
    }
    private var workspaceSheets: some View {
        workspaceLayout
        .sheet(item:$state.editing){host in HostEditor(host:host,folders:state.workspace.folders,save:{try state.save($0)},test:{host,password in state.open(host,test:true,password:password)})}
        .alert("New Folder",isPresented:$state.newFolder){TextField("Folder or nested/path",text:$folderName); Button("Create"){let name=folderName.trimmingCharacters(in:.whitespacesAndNewlines); if !name.isEmpty {state.addFolder(name)}; folderName=""}; Button("Cancel",role:.cancel){folderName=""}}
        .sheet(isPresented:$state.newSnippet){ VStack(alignment:.leading,spacing:12){Text("New Script").font(.headline); TextField("Name",text:$snippetName); TextEditor(text:$snippetText).font(.system(.body,design:.monospaced)).frame(height:150).border(c.border); Text("Scripts are inserted into the composer for review, never executed automatically.").font(.caption).foregroundStyle(.secondary); HStack{Spacer();Button("Cancel"){state.newSnippet=false};Button("Save"){state.saveSnippets(state.snippets+[Snippet(name:snippetName,text:snippetText)]); snippetName="";snippetText="";state.newSnippet=false}.keyboardShortcut(.defaultAction).disabled(snippetName.trimmingCharacters(in:.whitespaces).isEmpty)}}.padding(20).frame(width:460)}
    }
    private var workspaceDeletionDialogs: some View {
        workspaceSheets
        .alert("Delete Host?",isPresented:Binding(get:{confirmHost != nil},set:{if !$0 {confirmHost=nil}}),presenting:confirmHost){h in Button("Delete",role:.destructive){state.delete(h);confirmHost=nil};Button("Cancel",role:.cancel){}} message:{h in Text("Remove \(h.name) from the workspace? Active sessions remain open.")}
        .alert("Remove Folder?",isPresented:Binding(get:{confirmFolder != nil},set:{if !$0 {confirmFolder=nil}}),presenting:confirmFolder){f in Button("Remove",role:.destructive){state.deleteFolder(f);confirmFolder=nil};Button("Cancel",role:.cancel){}} message:{_ in Text("Hosts in this folder and its subfolders will be moved to the root.")}
        .alert("Delete Script?",isPresented:Binding(get:{confirmSnippet != nil},set:{if !$0 {confirmSnippet=nil}}),presenting:confirmSnippet){s in Button("Delete",role:.destructive){state.saveSnippets(state.snippets.filter{$0.id != s.id});confirmSnippet=nil};Button("Cancel",role:.cancel){}} message:{s in Text(s.name)}
    }
    private var workspaceDialogs: some View {
        workspaceDeletionDialogs
        .alert("Portlane",isPresented:Binding(get:{state.error != nil},set:{if !$0 {state.error=nil}})){Button("OK"){state.error=nil}} message:{Text(state.error ?? "")}
        .confirmationDialog("Send commands to terminal?",isPresented:Binding(get:{pendingCommand != nil},set:{if !$0 {pendingCommand=nil;pendingSession=nil}}),titleVisibility:.visible){Button("Send to \(pendingSession?.title ?? "terminal")"){if let command=pendingCommand{pendingSession?.stage(command)};pendingCommand=nil;pendingSession=nil};Button("Cancel",role:.cancel){pendingCommand=nil;pendingSession=nil}} message:{Text("Confirm that the target is at a shell prompt. Commands will execute immediately.")}
    }
    var sidebarView: some View {
        VSplitView {
            VStack(spacing:0) {
                HStack(spacing:0){Text("My Workspace").font(.system(size:13,weight:.semibold)).foregroundStyle(c.amber).padding(.leading,12);Spacer();SettingsLink{Image(systemName:"gearshape").font(.system(size:14,weight:.medium)).foregroundStyle(c.muted).frame(width:32,height:30)}.buttonStyle(.plain).help("Settings (⌘,)")}.frame(height:32).overlay(alignment:.bottom){c.border.frame(height:1)}
                HStack(spacing:0){TextField("Filter connections…",text:$state.search).textFieldStyle(.plain).font(.system(size:12)).padding(.leading,12).padding(.trailing,4);ToolButton(symbol:"folder.badge.plus",title:"New folder",color:c.muted){state.newFolder=true};ToolButton(symbol:"plus",title:"New SSH host",color:c.muted){state.editing=PortlaneCore.Host()}}.frame(height:32).overlay(alignment:.bottom){c.border.frame(height:1)}
                if state.workspace.hosts.isEmpty && state.workspace.folders.isEmpty {
                    VStack(spacing:9) {
                        Text("No saved connections").font(.system(size:12,weight:.medium))
                        Text("Add a host or import existing connections in Settings.").font(.system(size:11)).foregroundStyle(c.muted).fixedSize(horizontal:false,vertical:true)
                        Button("Add Host…"){state.editing=PortlaneCore.Host()}.controlSize(.small)
                    }.multilineTextAlignment(.center).padding(16).frame(maxWidth:.infinity,maxHeight:.infinity)
                } else {
                    ScrollView { LazyVStack(alignment:.leading,spacing:0) {
                        ForEach(tree, id:\.path){folder in folderRow(folder,depth:0)}
                        ForEach(filteredHosts.filter{$0.folder.isEmpty}){host in hostRow(host,depth:0)}
                    }.padding(.vertical,6) }.frame(maxHeight:.infinity)
                }
            }.frame(minHeight:170)
            VStack(spacing:0){HStack{Text("Scripts").font(.system(size:12,weight:.medium)).foregroundStyle(c.muted).padding(.leading,12);Spacer();ToolButton(symbol:"plus",title:"New script",color:c.muted){state.newSnippet=true}}.frame(height:32).overlay(alignment:.bottom){c.border.frame(height:1)}
                ScrollView{LazyVStack(alignment:.leading,spacing:0){if state.snippets.isEmpty{Text("Reusable commands and scripts").font(.system(size:11)).foregroundStyle(c.muted).padding(12)};ForEach(state.snippets){s in HStack(spacing:8){Image(systemName:"doc.text").foregroundStyle(c.green);Text(s.name).lineLimit(1);Spacer();ToolButton(symbol:"arrow.up.doc",title:"Open in composer",color:c.muted){state.composer=s.text;state.composerOpen=true}}.font(.system(size:12)).padding(.leading,12).frame(height:28).contextMenu{Button("Open in Composer"){state.composer=s.text;state.composerOpen=true};Button("Delete",role:.destructive){confirmSnippet=s}}}}}
            }.frame(minHeight:90,idealHeight:180)
        }.background(c.panel)
    }
    var filteredHosts:[PortlaneCore.Host] { state.workspace.hosts.filter{state.search.isEmpty || [$0.name,$0.address,$0.username,$0.folder].contains{$0.localizedCaseInsensitiveContains(state.search)}}.sorted{$0.name.localizedStandardCompare($1.name) == .orderedAscending} }
    struct FolderNode { var path:String;var name:String;var children:[FolderNode];var hosts:[PortlaneCore.Host] }
    var tree: [FolderNode] {
        let hosts = filteredHosts
        let explicitFolders: [String] = state.search.isEmpty ? state.workspace.folders : []
        let hostFolders = hosts.map { $0.folder }
        let paths: Set<String> = Set((explicitFolders + hostFolders).filter { !$0.isEmpty })
        func nodes(_ prefix: String) -> [FolderNode] {
            let base = prefix.isEmpty ? "" : prefix + "/"
            var children = Set<String>()
            for path in paths where path.hasPrefix(base) && path != prefix {
                let suffix = path.dropFirst(base.count)
                if let component = suffix.split(separator: "/").first {
                    children.insert(String(component))
                }
            }
            return children.sorted().map { name in
                let path = base + name
                let nested = nodes(path)
                let members = hosts.filter { $0.folder == path }
                return FolderNode(path: path, name: name, children: nested, hosts: members)
            }
        }
        return nodes("")
    }
    func folderRow(_ f:FolderNode,depth:Int)->AnyView { AnyView(FolderRow(name:f.name,depth:depth,color:c.amber,defaultOpen:true){ForEach(f.children,id:\.path){folderRow($0,depth:depth+1)};ForEach(f.hosts){hostRow($0,depth:depth+1)}}.contextMenu{Button("Add Host Here"){state.editing=PortlaneCore.Host(folder:f.path)};Button("Remove Folder",role:.destructive){confirmFolder=f.path}}) }
    func hostRow(_ host:PortlaneCore.Host,depth:Int)->some View { HostRow(host:host,depth:depth,state:state,c:c,delete:{confirmHost=host}) }
    func pane(_ p: Pane) -> some View {
        VStack(spacing:0) {
            tabBar(p).frame(height:32).layoutPriority(2)
            if let selected = p.sessions.first(where:{$0.id==p.selected}) {
                SessionContent(session:selected,c:c,reconnect:{state.reconnect(selected,in:p.id)},retryManually:{state.reconnect(selected,in:p.id,allowSavedPassword:false)}).id(selected.id)
                    .frame(maxWidth:.infinity,maxHeight:.infinity).clipped()
            } else { emptyTerminal(p) }
        }.frame(maxWidth:.infinity,maxHeight:.infinity).clipped()
    }
    func tabBar(_ p: Pane) -> some View {
        HStack(spacing:0) {
            ScrollView(.horizontal,showsIndicators:false) {
                HStack(spacing:0) {
                    ForEach(p.sessions) { s in
                        SessionTab(session:s,selected:p.selected==s.id,c:c,select:{state.select(s,in:p.id)},close:{state.close(s,in:p.id)})
                            .fixedSize(horizontal:true,vertical:false)
                    }
                    ToolButton(symbol:"plus",title:"New local terminal",color:c.muted){state.open(in:p.id)}
                }.fixedSize(horizontal:true,vertical:false)
            }.frame(maxWidth:.infinity)
            if let host = p.sessions.first(where:{$0.id==p.selected})?.host {
                ToolButton(symbol:"folder",title:"Open SFTP session",color:c.muted){state.open(host,sftp:true,in:p.id)}
            }
            Menu {
                Button("Split Left / Right"){state.activePane=p.id;state.split(sideBySide:true)}
                Button("Split Top / Bottom"){state.activePane=p.id;state.split(sideBySide:false)}
                if state.panes.count>1 {Button("Close Pane",role:.destructive){state.closePane(p.id)}}
            } label: {Image(systemName:"rectangle.split.2x1").font(.system(size:13)).foregroundStyle(c.muted).frame(width:32,height:28)}
            .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width:34).help("Pane actions")
        }.frame(maxWidth:.infinity).frame(height:32).background(c.panel).overlay(alignment:.bottom){c.border.frame(height:1)}.clipped()
    }
    func emptyTerminal(_ p: Pane) -> some View {
        VStack(spacing:12) {
            Image(systemName:"terminal").font(.system(size:35,weight:.ultraLight)).foregroundStyle(c.muted)
            Text("Your terminal, organized.").font(.system(size:18,weight:.medium))
            Text("Select a saved host or open a local terminal.").font(.system(size:12)).foregroundStyle(c.muted)
            HStack {Button("Local Terminal"){state.open(in:p.id)};Button("New SSH Host…"){state.editing=PortlaneCore.Host()}}.controlSize(.small)
        }.frame(maxWidth:.infinity,maxHeight:.infinity).background(c.terminal)
    }
    var composerView:some View { VStack(spacing:0){Button{state.composerOpen.toggle()}label:{HStack(spacing:7){Image(systemName:state.composerOpen ? "chevron.down":"chevron.up").font(.system(size:10,weight:.semibold));Text("Command Composer").font(.system(size:12,weight:.semibold));Spacer();Text("Review before sending").font(.system(size:10)).foregroundStyle(c.muted)}.padding(.horizontal,12).frame(height:30).contentShape(Rectangle())}.buttonStyle(.plain);if state.composerOpen{TextEditor(text:$state.composer).font(.system(size:13,design:.monospaced)).scrollContentBackground(.hidden).frame(height:100).padding(6).background(c.terminal);HStack{Text(state.selectedSession?.title ?? "No selected session").font(.caption).foregroundStyle(c.muted);Spacer();Button("Clear"){state.composer=""};Button("Copy"){NSPasteboard.general.clearContents();NSPasteboard.general.setString(state.composer,forType:.string)};Button("Send to Terminal"){pendingSession=state.selectedSession;pendingCommand=state.composer.replacingOccurrences(of:"\r\n",with:"\n").replacingOccurrences(of:"\n",with:"\r")+"\r"}.disabled(state.selectedSession == nil || state.selectedSession?.ended == true || state.composer.isEmpty)}.controlSize(.small).padding(8)}}.background(c.panel).overlay(alignment:.top){c.border.frame(height:1)} }
}
struct FolderRow<Content:View>:View {let name:String;let depth:Int;let color:Color;@State var defaultOpen:Bool;@ViewBuilder var content:()->Content;var body:some View{VStack(alignment:.leading,spacing:0){Button{defaultOpen.toggle()}label:{HStack(spacing:6){Image(systemName:defaultOpen ? "chevron.down":"chevron.right").font(.system(size:8,weight:.semibold)).foregroundStyle(.secondary).frame(width:10);Image(systemName:defaultOpen ? "folder":"folder").foregroundStyle(color);Text(name).lineLimit(1);Spacer()}.font(.system(size:12)).padding(.leading,7+CGFloat(depth)*14).frame(height:26).contentShape(Rectangle())}.buttonStyle(.plain);if defaultOpen{content()}}} }
struct HostRow:View {let host:PortlaneCore.Host;let depth:Int;@ObservedObject var state:AppState;let c:Chrome;let delete:()->Void;@State private var hover=false;var body:some View{HStack(spacing:8){Button{state.open(host)}label:{HStack(spacing:8){Image(systemName:"terminal").font(.system(size:12)).foregroundStyle(state.panes.flatMap(\.sessions).contains(where:{$0.host?.id==host.id && !$0.ended && $0.started}) ? c.green : c.muted);Text(host.name).font(.system(size:12)).lineLimit(1);Spacer(minLength:0)}.contentShape(Rectangle())}.buttonStyle(.plain);ToolButton(symbol:"powerplug",title:"Connect to \(host.name)",color:c.green){state.open(host)}}.padding(.leading,12+CGFloat(depth)*14).padding(.trailing,3).frame(height:26).background(hover ? c.selection:Color.clear).onHover{hover=$0}.help("\(host.username.isEmpty ? "":host.username+"@")\(host.address):\(host.port)").contextMenu{Button("Connect"){state.open(host)};Button("Open SFTP"){state.open(host,sftp:true)};Divider();Button("Edit…"){state.editing=host};Button("Duplicate…"){var h=host;h.id=UUID();h.name += " Copy";state.editing=h};Button("Delete…",role:.destructive,action:delete)}} }
struct SessionTab:View { @ObservedObject var session:Session;let selected:Bool;let c:Chrome;let select:()->Void;let close:()->Void;@State private var hover=false;var body:some View{HStack(spacing:7){Button(action:select){HStack(spacing:7){Image(systemName:session.host == nil ? "terminal":session.isSFTP ? "folder":"powerplug").rotationEffect(.degrees(session.host != nil && !session.isSFTP ? -90 : 0)).foregroundStyle(session.ended ? c.muted:c.green).font(.system(size:12));Text(session.title).font(.system(size:12,weight:selected ? .medium:.regular)).foregroundStyle(selected ? c.text:c.muted).lineLimit(1)}.padding(.leading,10).padding(.vertical,6).contentShape(Rectangle())}.buttonStyle(.plain);Button(action:close){Image(systemName:"xmark").font(.system(size:9,weight:.medium)).foregroundStyle(c.muted).frame(width:18,height:20)}.buttonStyle(.plain).help("Close session")}.padding(.trailing,4).frame(height:31).background(selected ? c.terminal:hover ? c.selection:c.panel).overlay(alignment:.bottom){if selected{c.green.frame(height:2)}}.overlay(alignment:.trailing){c.border.frame(width:1)}.onHover{hover=$0}} }
struct SessionContent: View {
    @ObservedObject var session: Session
    let c: Chrome
    let reconnect: () -> Void
    let retryManually: () -> Void
    private var status: String {
        if let error = session.startupError { return error }
        if session.ended {
            if session.isTest && session.exitCode == 0 { return "Connection test passed" }
            if session.exitCode == 255 { return "SSH connection failed. See terminal output for details." }
            if session.isTest { return "Connection test failed or remote command unsupported (exit \(session.exitCode.map { String($0) } ?? "unknown"))." }
            return "Session ended" + (session.exitCode.map{" (exit \($0))"} ?? "")
        }
        if !session.started { return "Opening session…" }
        if session.isTest { return "Testing SSH connection — respond to any authentication prompt." }
        if session.isSFTP { return "SFTP · use ls, get, put, lcd and bye in the terminal." }
        return session.host == nil ? "Local terminal" : "SSH · respond to any authentication or host-key prompt in the terminal or dialog."
    }
    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:7) {
                if !session.started && !session.ended { ProgressView().controlSize(.mini) }
                Image(systemName:session.ended ? (session.isTest && session.exitCode == 0 ? "checkmark.circle" : "info.circle") : "terminal").foregroundStyle(c.muted)
                Text(status).font(.system(size:10)).foregroundStyle(c.muted).lineLimit(2)
                Spacer(minLength:4)
                if session.ended {
                    if session.host?.authMode == .password { Button("Enter Password",action:retryManually).controlSize(.mini).help("Retry without using the saved password") }
                    Button("Reconnect",action:reconnect).controlSize(.mini)
                }
            }.padding(.horizontal,8).padding(.vertical,4).frame(minHeight:24).background(c.panel)
            TerminalSurface(session:session).padding(.leading,6).padding(.top,4).frame(maxWidth:.infinity,maxHeight:.infinity).clipped()
        }.background(c.terminal).frame(maxWidth:.infinity,maxHeight:.infinity).clipped()
    }
}
