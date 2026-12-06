import SwiftUI
import AppKit
import SwiftTerm
import PortlaneCore

final class Session: NSObject, ObservableObject, Identifiable, LocalProcessTerminalViewDelegate {
    let id = UUID()
    let host: PortlaneCore.Host?
    let isSFTP: Bool
    let terminal: LocalProcessTerminalView
    @Published var ended = false
    @Published var exitCode: Int32?
    private var started = false
    var title: String { (isSFTP ? "SFTP — " : "") + (host?.name ?? "Local Terminal") }
    init(host: PortlaneCore.Host? = nil, sftp: Bool = false) {
        self.host = host; self.isSFTP = sftp
        terminal = LocalProcessTerminalView(frame: CGRect(x:0,y:0,width:800,height:500))
        super.init()
        terminal.processDelegate = self
        appearance()
    }
    func appearance() {
        let size = UserDefaults.standard.object(forKey:"fontSize") as? Double ?? 14
        let light = UserDefaults.standard.bool(forKey:"lightTheme")
        terminal.font = NSFont(name:"Menlo",size:CGFloat(size)) ?? .monospacedSystemFont(ofSize:CGFloat(size),weight:.regular)
        terminal.nativeBackgroundColor = light ? NSColor(white:0.98,alpha:1) : NSColor(white:0.067,alpha:1)
        terminal.nativeForegroundColor = light ? NSColor(white:0.12,alpha:1) : NSColor(white:0.83,alpha:1)
        terminal.caretColor = light ? .darkGray : .lightGray
        terminal.layer?.backgroundColor = terminal.nativeBackgroundColor.cgColor
        terminal.needsDisplay = true
    }
    func start() {
        guard !started, !ended else { return }; started = true
        var env = ProcessInfo.processInfo.environment
        env["TERM"] = "xterm-256color"
        env["COLORTERM"] = "truecolor"
        env["LANG"] = env["LANG"] ?? "en_US.UTF-8"
        let environment = env.map { "\($0.key)=\($0.value)" }
        if let host {
            do { terminal.startProcess(executable:isSFTP ? "/usr/bin/sftp" : "/usr/bin/ssh",args:try host.arguments(sftp:isSFTP),environment:environment,currentDirectory:NSHomeDirectory()) }
            catch { ended = true }
        } else {
            let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
            terminal.startProcess(executable:FileManager.default.isExecutableFile(atPath:shell) ? shell : "/bin/zsh",args:["-l"],environment:environment,currentDirectory:NSHomeDirectory())
        }
    }
    func stop() { if started && !ended { terminal.terminate() }; ended = true }
    func stage(_ text: String) { guard !ended, started else { return }; terminal.send(source: terminal, data:Array(text.utf8)[...]) }
    func sizeChanged(source: LocalProcessTerminalView,newCols:Int,newRows:Int) {}
    func setTerminalTitle(source: LocalProcessTerminalView,title:String) {}
    func hostCurrentDirectoryUpdate(source: TerminalView,directory:String?) {}
    func processTerminated(source: TerminalView,exitCode:Int32?) { DispatchQueue.main.async { [weak self] in self?.exitCode = exitCode; self?.ended = true } }
}
struct Pane: Identifiable { var id = UUID(); var sessions: [Session] = []; var selected: UUID? }
struct Snippet: Codable, Identifiable, Equatable { var id = UUID(); var name: String; var text: String }
final class AppState: ObservableObject {
    @Published var workspace = Workspace()
    @Published var snippets: [Snippet] = []
    @Published var panes = [Pane()]
    @Published var activePane: UUID?
    @Published var vertical = false
    @Published var error: String?
    @Published var search = ""
    @Published var editing: PortlaneCore.Host?
    @Published var newFolder = false
    @Published var newSnippet = false
    @Published var composer = ""
    @Published var composerOpen = false
    private let directory = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Portlane",isDirectory:true)
    private var loadFailed = false
    init() {
        activePane = panes[0].id
        do {
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            let url = directory.appendingPathComponent("hosts.json")
            if FileManager.default.fileExists(atPath:url.path) { workspace = try Transfer.decode(Data(contentsOf:url),format:.json) }
        } catch { loadFailed = true; self.error = "Could not load saved hosts. Original file will not be overwritten. \(error.localizedDescription)" }
        do { let url = directory.appendingPathComponent("snippets.json"); if FileManager.default.fileExists(atPath:url.path) { snippets = try JSONDecoder().decode([Snippet].self,from:Data(contentsOf:url)) } } catch { self.error = error.localizedDescription }
    }
    func persist(_ new: Workspace) {
        guard !loadFailed else { error = "Host storage is unavailable. Back up and repair hosts.json before saving."; return }
        do { let url = directory.appendingPathComponent("hosts.json"); try Transfer.encode(new,format:.json).write(to:url,options:.atomic); try? FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:url.path); workspace = new } catch { self.error = error.localizedDescription }
    }
    func save(_ host: PortlaneCore.Host) {
        var w = workspace
        if let i = w.hosts.firstIndex(where:{$0.id == host.id}) { w.hosts[i] = host } else { w.hosts.append(host) }
        if !host.folder.isEmpty && !w.folders.contains(host.folder) { w.folders.append(host.folder) }; persist(w)
    }
    func delete(_ host: PortlaneCore.Host) { var w = workspace; w.hosts.removeAll{$0.id == host.id}; persist(w) }
    func addFolder(_ name:String) { var w = workspace; if !w.folders.contains(name) { w.folders.append(name) }; persist(w) }
    func deleteFolder(_ path:String) { var w = workspace; w.folders.removeAll{$0 == path || $0.hasPrefix(path+"/")}; for i in w.hosts.indices where w.hosts[i].folder == path || w.hosts[i].folder.hasPrefix(path+"/") { w.hosts[i].folder = "" }; persist(w) }
    func saveSnippets(_ list:[Snippet]) { do { try JSONEncoder().encode(list).write(to:directory.appendingPathComponent("snippets.json"),options:.atomic); snippets = list } catch { self.error = error.localizedDescription } }
    var selectedSession: Session? { guard let p = panes.first(where:{$0.id == activePane}) else { return nil }; return p.sessions.first{$0.id == p.selected} }
    func open(_ host: PortlaneCore.Host? = nil, sftp: Bool = false, in paneID: UUID? = nil) {
        do { try host?.validate() } catch { self.error = error.localizedDescription; return }
        let i = panes.firstIndex{$0.id == (paneID ?? activePane)} ?? 0
        let session = Session(host:host,sftp:sftp); panes[i].sessions.append(session); panes[i].selected = session.id; activePane = panes[i].id
    }
    func select(_ session:Session,in pane:UUID) { guard let i = panes.firstIndex(where:{$0.id == pane}) else {return}; panes[i].selected = session.id; activePane = pane; DispatchQueue.main.async { session.terminal.window?.makeFirstResponder(session.terminal) } }
    func close(_ session:Session,in pane:UUID) {
        guard let i = panes.firstIndex(where:{$0.id == pane}), let j = panes[i].sessions.firstIndex(where:{$0.id == session.id}) else {return}
        session.stop(); panes[i].sessions.remove(at:j)
        if panes[i].selected == session.id { panes[i].selected = panes[i].sessions.isEmpty ? nil : panes[i].sessions[min(j,panes[i].sessions.count-1)].id }
    }
    func trackFocus(_ window:NSWindow) { if let pane = panes.first(where: { p in p.sessions.contains(where: { $0.terminal === window.firstResponder }) }), activePane != pane.id { activePane = pane.id } }
    func closeSelected() { if let s = selectedSession,let p = activePane { close(s,in:p) } }
    func split(sideBySide:Bool) {
        if panes.count == 2 { vertical = sideBySide; return }
        let host = selectedSession?.host; vertical = sideBySide; let p = Pane(); panes.append(p); activePane = p.id; open(host,in:p.id)
    }
    func closePane(_ id:UUID) { guard panes.count > 1, let i = panes.firstIndex(where:{$0.id == id}) else {return}; panes[i].sessions.forEach{$0.stop()}; panes.remove(at:i); activePane = panes[0].id }
    func applyAppearance() { panes.flatMap(\.sessions).forEach{$0.appearance()} }
    func stopAll() { panes.flatMap(\.sessions).forEach{$0.stop()} }
}

// Session objects own the terminal view, so tab switches and sidebar toggles don't kill the PTY.
struct TerminalSurface: NSViewRepresentable {
    let session: Session
    func makeNSView(context: Context) -> NSView { let host = NSView(); attach(to:host); return host }
    func updateNSView(_ view:NSView,context:Context) { attach(to:view) }
    func attach(to container:NSView) {
        let term = session.terminal
        if term.superview !== container {
            container.subviews.forEach{$0.removeFromSuperview()}; term.removeFromSuperview(); if container.bounds.width > 20 && container.bounds.height > 20 { term.frame = container.bounds }; term.autoresizingMask = [.width,.height]; container.addSubview(term)
            DispatchQueue.main.async { [weak container,weak session] in guard let session,let container,session.terminal.superview === container else{return}; session.start(); container.window?.makeFirstResponder(session.terminal) }
        }
    }
}
