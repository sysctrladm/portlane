import SwiftUI
import PortlaneCore
import AppKit
import UniformTypeIdentifiers

struct Chrome {
    let light: Bool
    var accent: String = "54DFBB"
    private var palette: InterfacePalette { InterfacePalette(light: light) }
    var terminal: Color { palette.gray(palette.workspace) }
    var panel: Color { palette.gray(palette.panel) }
    var border: Color { palette.gray(palette.border) }
    var text: Color { palette.gray(palette.text) }
    var muted: Color { palette.gray(palette.muted) }
    var selection: Color { palette.gray(palette.selection) }
    var green: Color { light && accent == "54DFBB" ? uiColor("18765E") : uiColor(accent) }
    var sage: Color { uiColor(light ? "527D70" : "83A99C") }
    var red: Color { uiColor(light ? "B23A46" : "E06C75") }
    var amber: Color { light ? Color(red:0.56,green:0.35,blue:0.05) : Color(red:0.85,green:0.64,blue:0.30) }
}
struct ToolButton: View {
    let symbol:InterfaceGlyph; let title:String; var color:Color = .secondary; var action:()->Void
    @State private var hover = false
    @Environment(\.isEnabled) private var enabled
    @AppStorage(InterfaceThemePreference.key) private var light = InterfaceThemePreference.defaultLight
    var body: some View { Button(action:action) { PortlaneIcon(glyph:symbol,color:(!enabled && !light) ? InterfacePalette(light:false).gray(InterfacePalette.disabledDarkIcon) : color).portlaneIconControlFrame().background(hover && enabled ? Color.primary.opacity(0.08):Color.clear,in:RoundedRectangle(cornerRadius:4)).opacity(enabled || !light ? 1 : 0.42).contentShape(Rectangle()) }.buttonStyle(.plain).help(title).accessibilityLabel(title).onHover{hover=$0} }
}
private enum WorkspaceDialogRoute: String, Identifiable {
    case quickConnect, editHost, editFolder, newFolder, newScript, deleteHost, deleteFolder, deleteScript, sendCommands, closeSession, notice
    var id: String { rawValue }
}
struct WorkspaceView: View {
    @ObservedObject var state:AppState
    @ObservedObject private var updates = SoftwareUpdates.shared
    @AppStorage(ShortcutPreferences.storageKey) private var storedShortcuts = "{}"
    private func shortcutHint(_ title: String, _ action: ShortcutAction) -> String {
        let binding = ShortcutPreferences(stored: storedShortcuts).binding(for: action)
        return binding.isUnassigned ? title : "\(title) (\(binding.display))"
    }
    @AppStorage("sidebarVisible") private var sidebar = true
    @AppStorage("sidebarWidth") private var sidebarWidth = 230.0
    @AppStorage("scriptsPanelExpanded") private var scriptsExpanded = false
    @AppStorage("scriptsPanelFraction") private var scriptsFraction = ScriptsPanelLayout.defaultFraction
    @GestureState private var scriptsDragTranslation: Double? = nil
    @AppStorage(InterfaceThemePreference.key) private var light = InterfaceThemePreference.defaultLight
    @AppStorage("fontSize") private var fontSize = 14.0
    @AppStorage("accentColor") private var accent = "54DFBB"
    @AppStorage("terminalFont") private var terminalFont = "Menlo"
    @AppStorage("terminalTheme") private var terminalTheme = "Follow Interface"
    @AppStorage("customTerminalBackground") private var customBG = "111111"
    @AppStorage("customTerminalForeground") private var customFG = "D4D4D4"
    @AppStorage("customTerminalANSI") private var customANSI = TerminalPalette.all[0].ansi.joined(separator:" ")
    @StateObject private var addMenuAnchor = FormMenuAnchor()
    @StateObject private var sortMenuAnchor = FormMenuAnchor()
    @State private var resizeStart:Double?
    @State private var snippetName = ""
    @State private var snippetText = ""
    @State private var snippetError: String?
    @State private var confirmHost:PortlaneCore.Host?
    @State private var confirmFolder:String?
    @State private var editFolder:String?
    @State private var confirmSnippet:Snippet?
    @State private var pendingCommand: String?
    @State private var pendingSession: Session?
    @State private var pendingEpoch: UUID?
    @State private var pendingSource: String?
    @AppStorage("composerHeight") private var composerHeight = 150.0
    @GestureState private var composerDrag: Double = 0
    @State private var dialogGate = DialogRouteGate<WorkspaceDialogRoute>()
    @State private var dialogRoute: WorkspaceDialogRoute?
    @State private var connectAfterHostEditor: PortlaneCore.Host?
    private var c:Chrome { Chrome(light:light,accent:accent) }
    var body: some View {
        workspaceLayout
            .sheet(item:$dialogRoute,onDismiss:finishDialog){ route in dialogContent(route).portlaneSheetSurface() }
            .onAppear { reconcileDialogs() }
            .onReceive(NotificationCenter.default.publisher(for:LocalVault.didLock)) { _ in
                state.clearComposerDrafts();snippetName="";snippetText="";state.quickConnect=false;state.editing=nil;state.newFolder=false;state.newSnippet=false
                confirmHost=nil;confirmFolder=nil;editFolder=nil;confirmSnippet=nil;clearPendingCommand();state.cancelCloseRequest();state.error=nil;connectAfterHostEditor=nil;dialogRoute=nil
            }
            .onChange(of:pendingDialogs) { _,_ in reconcileDialogs() }
            .onReceive(NotificationCenter.default.publisher(for:NSWindow.didUpdateNotification)){ note in if let window=note.object as? NSWindow {state.trackFocus(window)} }
            .onChange(of:light){_,value in state.applyAppearance(); SettingsWindowController.shared.updateAppearance(light: value)}
            .onChange(of:fontSize){_,_ in state.applyAppearance()}
            .onChange(of:terminalFont){_,_ in state.applyAppearance()}
            .onChange(of:terminalTheme){_,_ in state.applyAppearance()}
            .onChange(of:customBG){_,_ in state.applyAppearance()}
            .onChange(of:customFG){_,_ in state.applyAppearance()}
            .onChange(of:customANSI){_,_ in state.applyAppearance()}
    }
    private var workspaceLayout: some View {
        VStack(spacing:0) {
            // Both bottom headers share the same vertical baseline.
            HStack(alignment: .bottom, spacing:0) {
                if sidebar {
                    sidebarView.frame(width:sidebarWidth)
                    Rectangle().fill(c.border).frame(width:1).overlay { Color.clear.frame(width:7).contentShape(Rectangle()).gesture(DragGesture(coordinateSpace:.global).onChanged { v in if resizeStart == nil { resizeStart = sidebarWidth }; sidebarWidth = min(420,max(175,(resizeStart ?? sidebarWidth)+Double(v.translation.width))) }.onEnded{_ in resizeStart=nil}) }.zIndex(2)
                }
                VStack(spacing:0) {
                    Group {
                        if state.panes.count == 2 {
                            if state.vertical { HSplitView { pane(state.panes[0]).frame(minWidth:210); pane(state.panes[1]).frame(minWidth:210) } }
                            else { VSplitView { pane(state.panes[0]).frame(minHeight:140); pane(state.panes[1]).frame(minHeight:140) } }
                        } else if let p = state.panes.first { pane(p) }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .bottomTrailing) {
                        if updates.notice, updates.release != nil { UpdateNoticeView(c: c) }
                    }
                    if state.selectedSession?.isSFTP != true { composerView }
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            }
            HStack(spacing:0) {
                HStack(spacing:0) {
                    ToolButton(symbol:.settings,title:shortcutHint("Settings", .settings),color:c.muted) {
                        SettingsWindowController.shared.show(state: state)
                    }
                    Color.clear.frame(width:WorkspaceToolbarLayout.actionGap,height:1)
                    ToolButton(symbol:.lock,title:shortcutHint("Lock Credential Vault", .lockVault),color:c.muted){LocalVault.shared.lock()}
                    Rectangle().fill(c.border).frame(width:1,height:16)
                        .frame(width:WorkspaceToolbarLayout.footerActionDividerSlot)
                        .allowsHitTesting(false).accessibilityHidden(true)
                    ToolButton(symbol:.sidebar,title:shortcutHint(sidebar ? "Hide Sidebar" : "Show Sidebar", .sidebar),color:c.muted){sidebar.toggle()}
                }
                Spacer(minLength:WorkspaceToolbarLayout.actionGap)
                if let session = state.selectedSession, session.host != nil {
                    SessionFooterStatus(session:session,c:c,metrics:session.metrics).id(session.id)
                        .padding(.trailing, WorkspaceToolbarLayout.footerStatusOpticalInset)
                }
            }.padding(.horizontal, WorkspaceToolbarLayout.toolbarInset).frame(height:WorkspaceToolbarLayout.footerHeight).background(c.panel, ignoresSafeAreaEdges: []).overlay(alignment:.top){c.border.frame(height:1)}
        }.background(c.terminal, ignoresSafeAreaEdges: []).foregroundStyle(c.text).preferredColorScheme(light ? .light:.dark)
        .frame(minWidth: WorkspaceWindowLayout.minimumContentSize.width, minHeight: WorkspaceWindowLayout.minimumContentSize.height).buttonStyle(PortlaneButtonStyle())
    }
    private var pendingDialogs: [WorkspaceDialogRoute] {
        var result: [WorkspaceDialogRoute] = []
        if state.quickConnect {result.append(.quickConnect)}
        if state.editing != nil {result.append(.editHost)}
        if state.newFolder {result.append(.newFolder)}
        if editFolder != nil {result.append(.editFolder)}
        if state.newSnippet {result.append(.newScript)}
        if confirmHost != nil {result.append(.deleteHost)}
        if confirmFolder != nil {result.append(.deleteFolder)}
        if confirmSnippet != nil {result.append(.deleteScript)}
        if pendingCommand != nil {result.append(.sendCommands)}
        if state.pendingCloseRequest != nil {result.append(.closeSession)}
        if state.error != nil {result.append(.notice)}
        return result
    }
    private func reconcileDialogs() {
        guard LocalVault.shared.unlocked else {return}
        if let active=dialogGate.active {
            if !pendingDialogs.contains(active) {dialogRoute=nil}
        } else if let next=dialogGate.next(pendingDialogs) {dialogRoute=next}
    }
    private func clearPendingCommand() { pendingCommand = nil; pendingSession = nil; pendingEpoch=nil;pendingSource=nil }
    private func finishDialog() {
        // Clear only the dismissed request; a new notice must not dismiss an editor.
        if let route=dialogGate.active {
            switch route {
            case .quickConnect:state.quickConnect=false
            case .editHost:state.editing=nil
            case .newFolder:state.newFolder=false
            case .editFolder:editFolder=nil
            case .newScript:state.newSnippet=false;snippetError=nil
            case .deleteHost:confirmHost=nil
            case .deleteFolder:confirmFolder=nil
            case .deleteScript:confirmSnippet=nil
            case .sendCommands:clearPendingCommand()
            case .closeSession:state.cancelCloseRequest()
            case .notice:state.error=nil
            }
        }
        let savedHost = connectAfterHostEditor
        connectAfterHostEditor = nil
        dialogRoute=nil;dialogGate.dismissed()
        DispatchQueue.main.async {
            if let savedHost { state.selectedHost = savedHost.id; state.open(savedHost) }
            reconcileDialogs()
        }
    }
    @ViewBuilder private func dialogContent(_ route:WorkspaceDialogRoute) -> some View {
        switch route {
        case .quickConnect: QuickConnectView(state:state)
        case .editHost:
            if let host=state.editing {HostEditor(host:host,duplicateSource:state.duplicateDraftID == host.id ? state.duplicateSource : nil,folders:FolderPaths.all(state.workspace.folders + state.workspace.hosts.map(\.folder)),createFolder:{try state.addFolder($0)},save:{try state.save($0)},connect:{connectAfterHostEditor=$0})}
        case .editFolder:
            if let path = editFolder { PortlaneNewFolderDialog(name: String(path.split(separator: "/").last ?? ""), editing: true) { try state.renameFolder(path, name: $0) } }
        case .newFolder: PortlaneNewFolderDialog {try state.addFolder($0)}
        case .newScript:
            VStack(alignment:.leading,spacing:PortlanePopupDesign.spacing){PortlanePopupHeader("New Snippet"); TextField("Name",text:$snippetName.singleLine(.spaces)).lineLimit(1).portlaneField(); TextEditor(text:$snippetText).font(.system(.body,design:.monospaced)).frame(height:150).border(c.border).accessibilityLabel("Snippet Commands"); Text("Snippets are inserted into the composer for review, never executed automatically.").font(.caption).foregroundStyle(.secondary); if let snippetError {Text(snippetError).font(.caption).foregroundStyle(.red)}; PortlaneSurfaceDivider(); PortlaneDialogActions(confirmTitle: "Save", enabled: !snippetName.trimmingCharacters(in: .whitespaces).isEmpty, cancel: {snippetError=nil;state.newSnippet=false}, confirm: {do {try state.saveSnippetsChecked(state.snippets+[Snippet(name:snippetName,text:snippetText)]); snippetName="";snippetText="";snippetError=nil;state.newSnippet=false} catch {snippetError=error.localizedDescription}})}.padding(PortlanePopupDesign.padding).frame(width:460).buttonStyle(PortlaneButtonStyle(height:34))
        case .deleteHost:
            if let h=confirmHost {PortlaneDeleteHostDialog(host:h,cancel:{confirmHost=nil},confirm:{remove in confirmHost=nil;state.delete(h,deleteCredentials:remove)})}
        case .deleteFolder:
            if let f=confirmFolder {PortlaneDeleteFolderDialog(path:f,workspace:state.workspace,cancel:{confirmFolder=nil},confirm:{mode,remove in confirmFolder=nil;state.deleteFolder(f,mode:mode,deleteCredentials:remove)})}
        case .deleteScript:
            if let snippet=confirmSnippet {PortlaneConfirmationDialog(title:"Delete Snippet?",message:snippet.name,confirmTitle:"Delete",destructive:true,cancel:{confirmSnippet=nil},confirm:{confirmSnippet=nil;state.saveSnippets(state.snippets.filter{$0.id != snippet.id})})}
        case .closeSession:
            if let request = state.pendingCloseRequest {
                PortlaneConfirmationDialog(title: request.title, message: request.message, confirmTitle: request.confirmTitle,
                    destructive: true, cancel: { state.cancelCloseRequest() }, confirm: { state.confirmCloseRequest(request) })
                    .onExitCommand { state.cancelCloseRequest() }
            }
        case .notice: PortlaneNoticeDialog(title:"Portlane",message:state.error ?? "",close:{state.error=nil})
        case .sendCommands:
            VStack(alignment: .leading, spacing: PortlanePopupDesign.spacing) {
                PortlanePopupHeader("Run Commands?")
                Text("Target: \(pendingSession?.title ?? "Terminal") · \(pendingSession?.footerIdentity ?? "")").font(.headline)
                Text("Confirm that the target is at a shell prompt with no pending input. Commands will execute immediately.").font(.caption)
                ScrollView { Text(pendingSource ?? "").font(.system(.body, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }.frame(height: 140)
                PortlaneSurfaceDivider()
                PortlaneDialogActions(confirmTitle: "Run", destructive: true, defaultAction: false, cancelIsDefault: true, cancel: clearPendingCommand, confirm: {
                    if let command=pendingCommand, let session=pendingSession, LocalVault.shared.unlocked,
                       pendingEpoch == LocalVault.shared.epoch, state.selectedSession === session, session.composerReady { session.stage(command) }
                    clearPendingCommand()
                })
            }.padding(PortlanePopupDesign.padding).frame(width: 480).portlaneSheetSurface().onExitCommand(perform: clearPendingCommand)
        }
    }
    var sidebarView: some View {
        GeometryReader { geometry in
            let total = Double(geometry.size.height)
            let fraction = ScriptsPanelLayout.resizedFraction(totalHeight: total, fraction: scriptsFraction,
                                                               translation: scriptsDragTranslation ?? 0)
            let height = ScriptsPanelLayout.panelHeight(totalHeight: total, fraction: fraction, expanded: scriptsExpanded)
            VStack(spacing: 0) {
                hostsPanel.frame(height: CGFloat(max(0, total - height)))
                    .clipped()
                VStack(spacing: 0) {
                    if scriptsExpanded {
                        scriptsDivider(totalHeight: total)
                    }
                    scriptsHeader
                    if scriptsExpanded {
                        scriptsList
                            .frame(maxHeight: .infinity, alignment: .top)
                    }
                }
                .frame(height: CGFloat(height), alignment: .top)
                .clipped()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background(c.panel, ignoresSafeAreaEdges: [])
    }

    private var hostsPanel: some View {
        VStack(spacing:0) {
            HStack(spacing:0) {
                Text("My Workspace").font(.system(size:13,weight:.semibold))
                    .foregroundStyle(c.green).padding(.leading,WorkspaceToolbarLayout.contentInset)
                Spacer(minLength:0)
            }.frame(height:CGFloat(WorkspaceToolbarLayout.headerHeight)).overlay(alignment:.bottom){c.border.frame(height:1)}
            if WorkspaceToolbarLayout.usesCompactRow(sidebarWidth: sidebarWidth) {
                HStack(spacing:0) {
                    connectionFilter
                    connectionActions
                }.frame(height:CGFloat(WorkspaceToolbarLayout.headerHeight)).overlay(alignment:.bottom){c.border.frame(height:1)}
            } else {
                // Preserve a useful filter width at narrow sidebar sizes.
                HStack(spacing:0) {
                    connectionFilter
                }.frame(height:CGFloat(WorkspaceToolbarLayout.headerHeight)).overlay(alignment:.bottom){c.border.frame(height:1)}
                HStack(spacing:0) {
                    Spacer(minLength:0)
                    connectionActions
                }.frame(height:CGFloat(WorkspaceToolbarLayout.headerHeight)).overlay(alignment:.bottom){c.border.frame(height:1)}
            }
            if state.workspace.hosts.isEmpty && state.workspace.folders.isEmpty {
                VStack(spacing:9) {
                    Text("No Saved Connections").font(.system(size:12,weight:.medium))
                    Text("Add a host or import existing connections in Settings.").font(.system(size:11)).foregroundStyle(c.muted).fixedSize(horizontal:false,vertical:true)
                    Button("Add Host"){state.editing=state.newHost}.controlSize(.small)
                }.multilineTextAlignment(.center).padding(16).frame(maxWidth:.infinity,maxHeight:.infinity)
            } else {
                ScrollView { LazyVStack(alignment:.leading,spacing:0) {
                    ForEach(tree, id:\.path){folder in folderRow(folder,depth:0)}
                    ForEach(filteredHosts.filter{$0.folder.isEmpty}){host in hostRow(host,depth:0)}
                }.padding(.vertical,6) }.frame(maxHeight:.infinity).onDrop(of:[UTType.text],isTargeted:nil){providers in acceptHostDrop(providers,folder:"",before:nil)}
            }
        }
    }

    private var connectionFilter: some View {
        TextField("Filter Connections", text: $state.search.singleLine(.spaces)).lineLimit(1)
            .textFieldStyle(.plain).font(.system(size:12))
            .padding(.leading,WorkspaceToolbarLayout.contentInset).padding(.trailing,WorkspaceToolbarLayout.actionGap)
            .frame(maxWidth:.infinity)
            .accessibilityLabel("Filter Connections")
    }

    private var connectionActions: some View {
        HStack(spacing:WorkspaceToolbarLayout.actionGap) {
            ToolButton(symbol:.terminal,title:shortcutHint("Quick Connect", .quickConnect),color:c.muted){state.quickConnect=true}
            sortMenu
            ToolButton(symbol:.plus,title:"Create New",color:c.muted,action:openAddMenu)
            .background(FormMenuAnchorView(anchor:addMenuAnchor).allowsHitTesting(false).accessibilityHidden(true))
            .accessibilityHint("Opens the creation menu.")
        }.padding(.trailing, WorkspaceToolbarLayout.toolbarInset).fixedSize(horizontal:true,vertical:false)
    }

    @MainActor private func openAddMenu() {
        addMenuAnchor.show([
            .init(title:"New Local Terminal", selected:false, action:{state.open()}, glyph:.terminal),
            .init(title:"New Connection", selected:false, action:{state.editing=state.newHost}, glyph:.server),
            .init(title:"New Folder", selected:false, action:{state.newFolder=true}, glyph:.folder)
        ], extra:nil)
    }

    private func toggleScripts() {
        withAnimation(.easeInOut(duration: 0.15)) { scriptsExpanded.toggle() }
    }

    private var scriptsHeader: some View {
        let title = scriptsExpanded ? "Collapse Snippets" : "Expand Snippets"
        return HStack(spacing: WorkspaceToolbarLayout.actionGap) {
            Button(action: toggleScripts) {
                HStack(spacing: 0) {
                    Text("Snippets").font(.system(size: 12, weight: .medium)).foregroundStyle(c.text)
                    Spacer(minLength: 0)
                }
                .padding(.leading, WorkspaceToolbarLayout.contentInset)
                .frame(maxWidth: .infinity, minHeight: CGFloat(ScriptsPanelLayout.headerHeight))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(title)
            .accessibilityLabel(title)
            ToolButton(symbol: .plus, title: "New Snippet", color: c.muted) { state.newSnippet = true }
            ToolButton(symbol: scriptsExpanded ? .chevronDown : .chevronUp, title: title, color: c.muted, action: toggleScripts)
        }
        .padding(.trailing, WorkspaceToolbarLayout.toolbarInset)
        .frame(height: CGFloat(ScriptsPanelLayout.headerHeight))
        .overlay(alignment: .top) {
            if !scriptsExpanded { c.border.frame(height: 1).allowsHitTesting(false) }
        }
        .overlay(alignment: .bottom) {
            if scriptsExpanded { c.border.frame(height: 1).allowsHitTesting(false) }
        }
    }

    private func scriptsDivider(totalHeight: Double) -> some View {
        ZStack {
            c.panel
            Rectangle().fill(c.border).frame(height: 1)
        }
        .frame(height: CGFloat(ScriptsPanelLayout.dividerHeight))
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .global)
            .updating($scriptsDragTranslation) { value, translation, _ in
                translation = Double(value.translation.height)
            }
            .onEnded { value in
                scriptsFraction = ScriptsPanelLayout.resizedFraction(totalHeight: totalHeight, fraction: scriptsFraction,
                                                                    translation: Double(value.translation.height))
            })
        .simultaneousGesture(TapGesture(count: 2).onEnded {
            withAnimation(.easeInOut(duration: 0.15)) { scriptsFraction = ScriptsPanelLayout.defaultFraction }
        })
        .help("Drag to Resize Snippets; Double-Click to Reset")
        .accessibilityLabel("Snippets Panel Height")
        .accessibilityValue("\(Int((ScriptsPanelLayout.normalizedFraction(scriptsFraction) * 100).rounded())) Percent")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: scriptsFraction = ScriptsPanelLayout.normalizedFraction(ScriptsPanelLayout.normalizedFraction(scriptsFraction) + 0.05)
            case .decrement: scriptsFraction = ScriptsPanelLayout.normalizedFraction(ScriptsPanelLayout.normalizedFraction(scriptsFraction) - 0.05)
            @unknown default: break
            }
        }
        .accessibilityAction(named: Text("Restore Default Size")) { scriptsFraction = ScriptsPanelLayout.defaultFraction }
    }

    private var scriptsList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if state.snippets.isEmpty {
                    Text("Reusable Commands and Snippets").font(.system(size: 11)).foregroundStyle(c.muted).padding(WorkspaceToolbarLayout.contentInset)
                }
                ForEach(state.snippets) { s in
                    HStack(spacing: WorkspaceToolbarLayout.labelGap) {
                        PortlaneIcon(glyph: .fileText, color: c.green)
                        Text(s.name).lineLimit(1)
                        Spacer()
                        HStack(spacing: WorkspaceToolbarLayout.actionGap) {
                            ToolButton(symbol: .fileUp, title: "Add to Composer", color: c.muted) {
                                guard LocalVault.shared.unlocked, let session=state.selectedSession, !session.isSFTP else {return}
                                let combined = session.composerDraft.isEmpty ? s.text : session.composerDraft + "\n" + s.text
                                guard combined.utf8.count <= ComposerPolicy.maximumBytes else { state.error="Composer draft exceeds the size limit.";return }
                                session.composerDraft=combined;state.composerOpen=true
                            }.disabled(state.selectedSession == nil || state.selectedSession?.isSFTP == true)
                            ToolButton(symbol: .trash, title: "Delete Snippet", color: c.red) {
                                confirmSnippet = s
                            }
                        }
                    }
                    .font(.system(size: 12)).padding(.leading, WorkspaceToolbarLayout.contentInset).padding(.trailing, WorkspaceToolbarLayout.toolbarInset).frame(height: WorkspaceToolbarLayout.rowHeight)
                }
            }
        }
    }
    private var sortMenu: some View {
        ToolButton(symbol: .sort, title: "Sort Folders and Hosts", color: c.muted, action: openSortMenu)
            .background(FormMenuAnchorView(anchor: sortMenuAnchor).allowsHitTesting(false).accessibilityHidden(true))
            .accessibilityHint("Opens the workspace sorting menu.")
    }
    @MainActor private func openSortMenu() {
        sortMenuAnchor.show(ConfigurationReset.sortOptions.map { option in
            .init(title: ConfigurationReset.sortTitle(option), selected: state.sortMode == option,
                  action: { state.sortMode = option })
        }, extra: nil)
    }
    var filteredHosts:[PortlaneCore.Host] {
        let hosts=state.workspace.hosts.filter{state.search.isEmpty || [$0.name,$0.address,$0.username,$0.folder].contains{$0.localizedCaseInsensitiveContains(state.search)}}
        switch state.sortMode {case "Name (Z–A)":return hosts.sorted{$0.name.localizedStandardCompare($1.name) == .orderedDescending};case "Date added (newest)","Date added (oldest)":let ranks=Dictionary(state.hostAddedOrder.enumerated().map{($0.element,$0.offset)},uniquingKeysWith:{first,_ in first});return hosts.sorted{a,b in let x=ranks[a.id.uuidString] ?? Int.max;let y=ranks[b.id.uuidString] ?? Int.max;return state.sortMode=="Date added (newest)" ? x>y:x<y};case "Manual":return hosts;case "Recently opened":return hosts.sorted{(state.lastOpened[$0.id.uuidString] ?? 0) > (state.lastOpened[$1.id.uuidString] ?? 0)};default:return hosts.sorted{$0.name.localizedStandardCompare($1.name) == .orderedAscending}}
    }
    func acceptHostDrop(_ providers:[NSItemProvider],folder:String,before:UUID?)->Bool {
        guard let provider=providers.first else{return false};_=provider.loadObject(ofClass:NSString.self){value,_ in guard let text=value as? String,text.hasPrefix("portlane-host:"),let id=UUID(uuidString:String(text.dropFirst(14))) else{return};DispatchQueue.main.async{state.moveHost(id,to:folder,before:before)}};return true
    }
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
            let order = state.sortMode.hasPrefix("Date added") ? state.folderAddedOrder : state.workspace.folders + state.workspace.hosts.map(\.folder)
            func rank(_ name:String)->Int {let p=base+name;return order.firstIndex{$0==p || $0.hasPrefix(p+"/")} ?? Int.max}
            let ordered:[String]
            switch state.sortMode {case "Name (Z–A)":ordered=children.sorted{$0.localizedStandardCompare($1) == .orderedDescending};case "Date added (newest)":ordered=children.sorted{rank($0)>rank($1)};case "Manual","Date added (oldest)":ordered=children.sorted{rank($0)<rank($1)};case "Recently opened":ordered=children.sorted{a,b in
                func recent(_ name:String)->Double {let p=base+name;return state.workspace.hosts.filter{$0.folder==p || $0.folder.hasPrefix(p+"/")}.map{state.lastOpened[$0.id.uuidString] ?? 0}.max() ?? 0};return recent(a)>recent(b)
            };default:ordered=children.sorted{$0.localizedStandardCompare($1) == .orderedAscending}}
            return ordered.map { name in
                let path = base + name
                let nested = nodes(path)
                let members = hosts.filter { $0.folder == path }
                return FolderNode(path: path, name: name, children: nested, hosts: members)
            }
        }
        return nodes("")
    }
    func folderRow(_ f:FolderNode,depth:Int)->AnyView {
        AnyView(FolderRow(name:f.name,depth:depth,closedColor:c.sage,openColor:c.green,arrowColor:c.muted,
            selectionColor:c.selection,selected:state.selectedFolder == f.path,defaultOpen:true,
            select:{state.selectFolder(f.path)},add:{state.editing=PortlaneCore.Host(folder:f.path)},
            edit:{editFolder=f.path},delete:{confirmFolder=f.path},
            drag:{NSItemProvider(object:("portlane-folder:"+f.path) as NSString)},
            drop:{providers in guard let provider=providers.first else{return false};_=provider.loadObject(ofClass:NSString.self){value,_ in guard let text=value as? String else{return};DispatchQueue.main.async{if text.hasPrefix("portlane-host:"),let id=UUID(uuidString:String(text.dropFirst(14))){state.moveHost(id,to:f.path)}else if text.hasPrefix("portlane-folder:"){state.moveFolder(String(text.dropFirst(16)),before:f.path)}}};return true}) {
                ForEach(f.children,id:\.path){folderRow($0,depth:depth+1)};ForEach(f.hosts){hostRow($0,depth:depth+1)}
            })
    }
    func hostRow(_ host:PortlaneCore.Host,depth:Int)->some View { HostRow(host:host,depth:depth,state:state,c:c,delete:{confirmHost=host}).onDrag{NSItemProvider(object:("portlane-host:"+host.id.uuidString) as NSString)}.onDrop(of:[UTType.text],isTargeted:nil){acceptHostDrop($0,folder:host.folder,before:host.id)} }
    func pane(_ p: Pane) -> some View {
        VStack(spacing:0) {
            tabBar(p).frame(height:CGFloat(WorkspaceToolbarLayout.headerHeight)).layoutPriority(2)
            if let selected = p.sessions.first(where:{$0.id==p.selected}) {
                if let files=selected.files { SFTPWorkspaceView(model:files,c:c,reconnect:{state.reconnect(selected,in:p.id)},activatePane:{if state.activePane != p.id {state.activePane=p.id}}).simultaneousGesture(TapGesture().onEnded{state.activePane=p.id}).id(selected.id).frame(maxWidth:.infinity,maxHeight:.infinity).clipped() } else { SessionContent(session:selected,c:c,reconnect:{state.reconnect(selected,in:p.id)}).id(selected.id)
                    .frame(maxWidth:.infinity,maxHeight:.infinity).clipped() }
            } else { emptyTerminal(p) }
        }.frame(maxWidth:.infinity,maxHeight:.infinity).clipped()
    }
    func tabBar(_ p: Pane) -> some View {
        HStack(spacing:0) {
            PagedSessionTabs(pane: p, state: state, c: c).id(p.id)
                .frame(maxWidth: .infinity)
            HStack(spacing:WorkspaceToolbarLayout.actionGap) {
            if let selected = p.sessions.first(where:{$0.id==p.selected}), !selected.isSFTP, let host = selected.host, host.serial == nil {
                ToolButton(symbol:.folder,title:"Open SFTP File Manager",color:c.muted){state.open(host,sftp:true,in:p.id)}
            }
            ToolButton(symbol: .split, title: "Split Left / Right", color: c.muted) {
                state.activePane = p.id; state.split(sideBySide: true)
            }
            ToolButton(symbol: .splitDown, title: "Split Top / Bottom", color: c.muted) {
                state.activePane = p.id; state.split(sideBySide: false)
            }
            }.padding(.horizontal,WorkspaceToolbarLayout.toolbarInset).fixedSize(horizontal:true,vertical:false)
        }.frame(maxWidth:.infinity).frame(height:CGFloat(WorkspaceToolbarLayout.headerHeight)).background(c.panel, ignoresSafeAreaEdges: []).overlay(alignment:.bottom){c.border.frame(height:1).allowsHitTesting(false)}.clipped()
    }
    func emptyTerminal(_ p: Pane) -> some View {
        VStack(spacing:12) {
            PortlaneIconArtwork(glyph:.terminal,color:c.muted,size:35)
            Text("Your terminal, organized.").font(.system(size:18,weight:.medium))
            Text("Select a saved host or open a local terminal.").font(.system(size:12)).foregroundStyle(c.muted)
            HStack {Button("New Local Terminal"){state.open(in:p.id)};Button("New Connection"){state.editing=state.newHost};Button("Quick Connect"){state.activePane=p.id;state.quickConnect=true}}.controlSize(.small)
        }.frame(maxWidth:.infinity,maxHeight:.infinity).background(c.terminal, ignoresSafeAreaEdges: [])
    }
    private var composerHeader: some View {
        Button { state.composerOpen.toggle() } label: {
            HStack(spacing: InterfaceGlyph.labelSpacing) {
                PortlaneIcon(glyph: state.composerOpen ? .chevronDown : .chevronUp, color: c.muted)
                Text("Composer").font(.system(size: 12, weight: .medium)).foregroundStyle(c.text)
                Spacer(minLength: 0)
                if state.composerOpen {
                    Text("Review Before Sending").font(.system(size: 10)).foregroundStyle(c.muted)
                }
            }
            .padding(.horizontal, WorkspaceToolbarLayout.contentInset)
            .frame(maxWidth: .infinity)
            .frame(height: CGFloat(ScriptsPanelLayout.headerHeight))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(state.composerOpen ? "Collapse Composer" : "Expand Composer")
        .accessibilityValue(state.composerOpen ? "Expanded" : "Collapsed")
        .overlay(alignment: .bottom) {
            if state.composerOpen { c.border.frame(height: 1).allowsHitTesting(false) }
        }
    }

    private func requestRun(_ source: String, session: Session) {
        guard LocalVault.shared.unlocked, state.selectedSession === session, session.composerReady, pendingCommand == nil else {return}
        guard let payload = ComposerPolicy.payload(source, execute: true) else {state.error="Composer input contains unsupported control characters or exceeds the size limit.";return}
        pendingSession=session;pendingEpoch=LocalVault.shared.epoch;pendingSource=source;pendingCommand=payload
    }
    private func insert(_ source: String, session: Session) {
        guard LocalVault.shared.unlocked, state.selectedSession === session, session.composerReady,
              let payload=ComposerPolicy.payload(source, execute: false) else {return}
        session.stage(payload)
        if let terminal=session.terminalIfLoaded, let window=terminal.window, window.attachedSheet == nil {window.makeFirstResponder(terminal)}
    }
    private var effectiveComposerHeight: Double { min(300,max(85,(composerHeight.isFinite ? composerHeight : 150) - composerDrag)) }
    var composerView: some View {
        VStack(spacing: 0) {
            if state.composerOpen {
                Rectangle().fill(c.border).frame(height: 4).contentShape(Rectangle())
                    .gesture(DragGesture(coordinateSpace: .global).updating($composerDrag) { value, translation, _ in translation=Double(value.translation.height) }.onEnded { value in composerHeight=min(300,max(85,composerHeight-Double(value.translation.height))) })
                    .onTapGesture(count: 2) { composerHeight=150 }
                    .accessibilityLabel("Composer Height").accessibilityAdjustableAction { direction in
                        switch direction {case .increment: composerHeight=min(300,composerHeight+20);case .decrement: composerHeight=max(85,composerHeight-20);@unknown default:break}
                    }
            }
            composerHeader
            if state.composerOpen, let session=state.selectedSession, !session.isSFTP {
                SessionComposer(session: session, draftStore: session.draftStore, c: c, height: effectiveComposerHeight,
                    run: { requestRun($0, session: session) }, insert: { insert($0, session: session) },
                    save: { guard LocalVault.shared.unlocked, state.selectedSession === session, !session.composerDraft.isEmpty else {return};snippetName="";snippetText=session.composerDraft;snippetError=nil;state.newSnippet=true })
                    .id(session.id)
            }
        }
        .frame(maxWidth: .infinity)
        .fixedSize(horizontal: false, vertical: true)
        .background(c.panel, ignoresSafeAreaEdges: [])
        .overlay(alignment: .top) { c.border.frame(height: 1).allowsHitTesting(false) }
    }

}
struct FolderRow<Content: View>: View {
    let name: String
    let depth: Int
    let closedColor: Color
    let openColor: Color
    let arrowColor: Color
    let selectionColor: Color
    let selected: Bool
    @State var defaultOpen: Bool
    let select: () -> Void
    let add: () -> Void
    let edit: () -> Void
    let delete: () -> Void
    let drag: () -> NSItemProvider
    let drop: ([NSItemProvider]) -> Bool
    @ViewBuilder var content: () -> Content
    private var folderSymbol: InterfaceGlyph { defaultOpen ? .folderOpen : .folder }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: WorkspaceToolbarLayout.labelGap) {
                HStack(spacing: WorkspaceToolbarLayout.labelGap) {
                    PortlaneIcon(glyph: folderSymbol, color: defaultOpen ? openColor : closedColor)
                    Text(name).lineLimit(1)
                    Spacer(minLength: 0)
                }.frame(maxHeight: .infinity).contentShape(Rectangle())
                    .onTapGesture(count: 2) { select(); defaultOpen.toggle() }
                    .onTapGesture { select() }
                    .accessibilityElement(children: .combine).accessibilityLabel(name)
                    .accessibilityValue(selected ? "Selected" : "Not Selected")
                    .accessibilityAction { select() }
                Button { defaultOpen.toggle() } label: {
                    PortlaneIcon(glyph: defaultOpen ? .chevronDown : .chevronRight, color: arrowColor)
                        .portlaneIconControlFrame()
                }.buttonStyle(.plain).accessibilityLabel(defaultOpen ? "Collapse Folder" : "Expand Folder")
            }.font(.system(size: 12))
                .padding(.leading, WorkspaceToolbarLayout.treeLeadingInset(depth: depth))
                .padding(.trailing, WorkspaceToolbarLayout.toolbarInset)
                .frame(height: WorkspaceToolbarLayout.rowHeight)
                .background(selected ? selectionColor : Color.clear)
                .contentShape(Rectangle())
                .background(HostContextSelectionBridge(select: select))
                .contextMenu { Button("Add Host Here", action: add); Divider(); Button("Edit Folder", action: edit); Divider(); Button("Delete Folder", role: .destructive, action: delete) }
                .onDrag(drag)
                .onDrop(of: [UTType.text], isTargeted: nil, perform: drop)
            if defaultOpen { content() }
        }
    }
}

struct HostRow:View {
    let host:PortlaneCore.Host;let depth:Int;@ObservedObject var state:AppState;let c:Chrome;let delete:()->Void;@State private var hover=false
    private var sessions:[Session]{state.panes.flatMap(\.sessions).filter{$0.host?.id==host.id}}
    private var statusColor:Color {if host.serial != nil {if sessions.contains(where:{$0.serialReady && !$0.ended}){return c.green};if sessions.contains(where:{!$0.ended}){return c.amber};if sessions.contains(where:{$0.startupError != nil || ($0.exitCode ?? 0) != 0}){return c.red};return c.muted};if sessions.contains(where:{$0.files?.connected==true}){return c.green};if sessions.contains(where:{!$0.ended && !$0.isSFTP}){return sessions.contains(where:{$0.processLaunched && !$0.ended && !$0.isSFTP}) ? c.green:c.amber};if sessions.contains(where:{$0.files?.busy==true}){return c.amber};if sessions.contains(where:{$0.startupError != nil || $0.exitCode==255 || $0.files?.lifecycle.phase == .failed}){return c.red};return c.muted}
    var body:some View{HStack(spacing:WorkspaceToolbarLayout.labelGap){PortlaneIcon(glyph:host.serial == nil ? .terminal : .serial,color:statusColor);Text(host.name).font(.system(size:12)).lineLimit(1);Spacer(minLength:0)}.padding(.leading,WorkspaceToolbarLayout.treeLeadingInset(depth:depth)).padding(.trailing,WorkspaceToolbarLayout.toolbarInset).frame(height:WorkspaceToolbarLayout.rowHeight).background(state.selectedHost==host.id || hover ? c.selection:Color.clear).contentShape(Rectangle()).onTapGesture(count:2){state.selectedHost=host.id;state.open(host)}.onTapGesture{state.selectedHost=host.id}.onHover{hover=$0}.background(HostContextSelectionBridge(select: { state.selectedHost = host.id })).accessibilityElement(children:.combine).accessibilityLabel(host.name).accessibilityValue(state.selectedHost==host.id ? "Selected" : "Not Selected").accessibilityAction(named:Text("Connect")){state.selectedHost=host.id;state.open(host)}.help("\(host.fingerprint) · Double-click to connect. Mint indicates an active connection process or ready serial device.").contextMenu{Button("Connect"){state.open(host)};if host.serial == nil {Button("Open SFTP"){state.open(host,sftp:true)}};Divider();Button("Edit"){state.editing=host};Button("Duplicate"){state.duplicateHost(host)};Button("Delete",role:.destructive,action:delete)}}
}
// Observe context clicks without intercepting the existing SwiftUI menu or drag gestures.
private struct HostContextSelectionBridge: NSViewRepresentable {
    let select: () -> Void
    func makeNSView(context: Context) -> ContextView { ContextView() }
    func updateNSView(_ view: ContextView, context: Context) { view.select = select }
    static func dismantleNSView(_ view: ContextView, coordinator: ()) { view.stop() }
    final class ContextView: NSView {
        var select: (() -> Void)?
        private var monitor: Any?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .leftMouseDown]) { [weak self] event in
                guard let self, let window = self.window, event.window === window,
                      window.attachedSheet == nil, !self.isHiddenOrHasHiddenAncestor,
                      event.type == .rightMouseDown || event.modifierFlags.contains(.control),
                      self.bounds.contains(self.convert(event.locationInWindow, from: nil)),
                      self.visibleRect.contains(self.convert(event.locationInWindow, from: nil)) else { return event }
                self.select?()
                return event
            }
        }
        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }
}
struct SessionTab: View {
    @ObservedObject var session: Session
    let width: CGFloat
    let selected: Bool
    let c: Chrome
    let select: () -> Void
    let close: () -> Void
    let duplicate: () -> Void
    let duplicationEnabled: Bool
    let closeTabs: (WorkspaceCloseRequest.Scope) -> Void
    let canCloseTabs: (WorkspaceCloseRequest.Scope) -> Bool
    @State private var hover = false

    private var symbol: InterfaceGlyph { session.isSerial ? .serial : session.isSFTP ? .folder : .terminal }
    private var symbolColor: Color {
        switch session.phase {
        case .failed: return c.red
        case .disconnected: return c.muted
        case .connected, .running: return c.green
        default: return c.amber
        }
    }
    var body: some View {
        HStack(spacing: WorkspaceToolbarLayout.labelGap) {
            Button(action: select) {
                HStack(spacing: WorkspaceToolbarLayout.labelGap) {
                    PortlaneIcon(glyph: symbol, color: symbolColor)
                    Text(session.title).font(.system(size: 12, weight: selected ? .medium : .regular))
                        .foregroundStyle(selected ? c.text : c.muted).lineLimit(1).truncationMode(.tail)
                        .layoutPriority(-1)
                }
                .padding(.leading, WorkspaceToolbarLayout.contentInset)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: CGFloat(WorkspaceToolbarLayout.headerHeight))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(session.title)
            .help(session.title)
            .accessibilityValue(session.phase.title)
            .accessibilityAddTraits(selected ? .isSelected : [])

            // Use the same full 28-point hit area and hover behavior as every toolbar action.
            // Selection and closing are sibling buttons, not a nested gesture.
            ToolButton(symbol: .close, title: "Close Tab: \(session.title)", color: c.muted, action: close)
                .fixedSize(horizontal: true, vertical: true)
                .layoutPriority(1)
                .zIndex(1)
        }
        .padding(.trailing, WorkspaceToolbarLayout.actionGap)
        // The same fixed frame defines the content, background, underline and separator.
        .frame(width: width, height: CGFloat(WorkspaceToolbarLayout.headerHeight), alignment: .leading)
        .background(selected ? c.terminal : hover ? c.selection : c.panel)
        .overlay(alignment: .bottom) {
            if selected { c.green.frame(height: 2).allowsHitTesting(false) }
        }
        .overlay(alignment: .trailing) { c.border.frame(width: 1).allowsHitTesting(false) }
        .onHover { hover = $0 }
        .contextMenu {
            if session.isSerial { Button("Send Break") { session.sendBreak() }.disabled(!session.serialReady || session.ended) }
            Button("Duplicate Tab", action: duplicate).disabled(!duplicationEnabled)
            Divider()
            Button("Close Tab", action: close)
            ForEach(WorkspaceCloseRequest.Scope.allCases, id: \.self) { scope in
                Button(scope.title) { closeTabs(scope) }.disabled(!canCloseTabs(scope))
            }
        }
    }
}
struct SessionContent: View {
    @ObservedObject var session: Session
    let c: Chrome
    let reconnect: () -> Void
    private var status: String {
        if let error = session.startupError { return error }
        if session.ended {
            if session.isSerial && (session.exitCode ?? 0) != 0 { return "Serial connection failed or disconnected. See terminal output." }
            if session.host != nil && !session.isSerial && session.exitCode == 255 { return "SSH connection failed. See terminal output for details." }
            return "Session ended" + (session.exitCode.map{" (exit \($0))"} ?? "")
        }
        if session.phase == .pending || session.phase == .opening { return "Opening Session…" }
        return session.phase.title
    }
    @AppStorage(SFTPTransferDisplay.storageKey) private var storedTransferDisplay = SFTPTransferDisplay.defaultMode.rawValue
    @State private var showNoticeDetails = false
    private var floating: Bool { SFTPTransferDisplay(stored:storedTransferDisplay) == .floatingCard }
    private var reconnectInProgress: Bool {
        session.reconnecting && !session.ended && (session.footerPhase == .pending || session.footerPhase == .opening)
    }
    private var hasConnectionNotice: Bool { session.ended || reconnectInProgress }
    private var connectionNotice: some View {
        PortlaneOperationNotice(c:c,title:reconnectInProgress ? "Reconnecting…" : (session.host == nil ? "Session ended." : "Connection lost."),
            detail:status,floating:floating,connectionIssue:true,reconnecting:reconnectInProgress,
            reconnectDisabled:reconnectInProgress || session.serialStopping,notice:nil,showDetails:$showNoticeDetails,
            hover:{_ in},action:reconnect)
    }
    var body: some View {
        VStack(spacing:0) {
            if !hasConnectionNotice && (session.phase == .pending || session.phase == .opening) {
                HStack(spacing:WorkspaceToolbarLayout.labelGap) {
                    ProgressView().controlSize(.mini).accessibilityLabel("Opening Session")
                    PortlaneIcon(glyph:.terminal,color:c.muted)
                    Text(status).font(.system(size:10)).foregroundStyle(c.muted).lineLimit(2)
                    Spacer(minLength:4)
                }.padding(.horizontal,WorkspaceToolbarLayout.contentInset).padding(.vertical,4).frame(minHeight:24).background(c.panel, ignoresSafeAreaEdges: [])
            }
            TerminalSurface(session:session).frame(maxWidth:.infinity,maxHeight:.infinity).clipped()
                .overlay(alignment:.bottomTrailing) {
                    if hasConnectionNotice && floating {
                        connectionNotice
                            .modifier(PortlaneFloatingNoticeStyle(c: c, maximumWidth: 320,
                                scrollbarWidth: NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy)))
                    }
                }
            if hasConnectionNotice && !floating {
                connectionNotice.frame(maxWidth:.infinity).background(c.panel, ignoresSafeAreaEdges: [])
                    .overlay(alignment:.top){c.border.frame(height:1).allowsHitTesting(false)}
            }
            if let serial=session.host?.serial,session.serialReady && !session.ended {
                HStack(spacing:WorkspaceToolbarLayout.labelGap){
                    PortlaneIcon(glyph:.serial,color:c.green)
                    Text("Serial · \(serial.baud) · \(serial.bits)\(["N","O","E"][serial.parity])\(serial.stops)").font(.system(size:10)).foregroundStyle(c.muted)
                    Spacer();Button("Send Break"){session.sendBreak()}.controlSize(.mini)
                }.padding(.horizontal,WorkspaceToolbarLayout.contentInset).frame(height:WorkspaceToolbarLayout.footerHeight).background(c.panel, ignoresSafeAreaEdges: []).overlay(alignment:.top){c.border.frame(height:1)}
            }
        }.background(c.terminal, ignoresSafeAreaEdges: []).frame(maxWidth:.infinity,maxHeight:.infinity).clipped()
            .onChange(of:hasConnectionNotice){_,_ in showNoticeDetails=false}
            .onChange(of:storedTransferDisplay){_,_ in showNoticeDetails=false}
    }
}

// Only the selected status strip redraws every second, not the workspace or terminal.
private struct SessionFooterStatus: View {
    @ObservedObject var session: Session
    let c: Chrome
    @ObservedObject var metrics: SessionMetrics
    private var statistics: RemoteStatistics { metrics.statistics }
    private var showStatistics: Bool { session.footerPhase == .connected && !session.isSerial }
    private func metric(_ name: String, _ value: Int?) -> some View {
        Text(name + " " + (value.map { "\($0)%" } ?? "—"))
            .monospacedDigit().fixedSize(horizontal: true, vertical: false)
    }
    var body: some View {
        HStack(spacing:WorkspaceToolbarLayout.footerStatusGap) {
            if showStatistics {
                HStack(spacing:WorkspaceToolbarLayout.footerStatusGap) {
                    metric("CPU", statistics.cpu); Text("·")
                    metric("Mem", statistics.memory); Text("·")
                    metric("Disk", statistics.disk)
                }.help("Remote CPU utilization, memory usage and root filesystem usage")
                Rectangle().fill(c.border).frame(width:1,height:12)
            }
            if session.footerPhase == .connected, session.footerDuration.startedAt != nil {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(session.footerDuration.display(at:ProcessInfo.processInfo.systemUptime) ?? "—")
                        .monospacedDigit().fixedSize()
                }.help("Connected duration")
            }
            ConnectionStatusDot(phase: session.footerPhase, c: c)
                .help("\(session.footerIdentity) · \(session.footerPhase.title)")
        }.font(.system(size:10)).foregroundStyle(c.muted).lineLimit(1)

    }
}
