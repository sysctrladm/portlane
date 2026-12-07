import SwiftUI
import AppKit
import PortlaneCore

final class AppDelegate:NSObject,NSApplicationDelegate {
    weak var state:AppState?
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool { true }
    func applicationWillTerminate(_ notification:Notification){state?.stopAll()}
}
struct PortlaneApp:App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var state=AppState()
    @AppStorage("sidebarVisible") private var sidebar=true
    var body:some Scene {
        Window("Portlane",id:"workspace") { WorkspaceView(state:state).onAppear{delegate.state=state;AppAppearance.registerFonts();AppAppearance.applyIcon(UserDefaults.standard.string(forKey:"dockIcon") ?? IconPreference.defaultIcon.rawValue)} }
            .defaultSize(width:1160,height:800)
            .commands {
                CommandGroup(replacing:.newItem){Button("New Local Terminal"){state.open()}.keyboardShortcut("t",modifiers:.command);Button("New Connection…"){state.editing=PortlaneCore.Host()}.keyboardShortcut("n",modifiers:[.command,.shift])}
                CommandMenu("Workspace") {Button("Quick Connect…"){state.quickConnect=true}.keyboardShortcut("k",modifiers:.command);Button(sidebar ? "Hide Sidebar":"Show Sidebar"){sidebar.toggle()}.keyboardShortcut("b",modifiers:.command);Divider();Button("Split Left / Right"){state.split(sideBySide:true)}.keyboardShortcut("d",modifiers:.command);Button("Split Top / Bottom"){state.split(sideBySide:false)}.keyboardShortcut("d",modifiers:[.command,.shift]);Button("Close Terminal Tab"){state.closeSelected()}.keyboardShortcut("w",modifiers:.command).disabled(state.selectedSession == nil)}
                CommandMenu("Serial") { Button("Send Break"){state.selectedSession?.sendBreak()}.disabled(state.selectedSession?.serialReady != true || state.selectedSession?.ended == true) }
                CommandMenu("SFTP") {
                    Button("Upload Selected Items…") {
                        if let files = state.selectedSession?.files { NotificationCenter.default.post(name: .portlaneUpload, object: files) }
                    }.keyboardShortcut("u", modifiers: [.command, .shift])
                        .disabled(state.selectedSession?.files.map { !$0.connected || $0.busy || $0.localSelection.isEmpty } ?? true)
                    Button("Download Selected Items…") {
                        if let files = state.selectedSession?.files { NotificationCenter.default.post(name: .portlaneDownload, object: files) }
                    }.keyboardShortcut("j", modifiers: [.command, .shift])
                        .disabled(state.selectedSession?.files.map { !$0.connected || $0.busy || $0.remoteSelection.isEmpty } ?? true)
                }
            }
        Settings { SettingsView(state:state) }
    }
}
