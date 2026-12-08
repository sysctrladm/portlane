import SwiftUI
import AppKit
import PortlaneCore

final class AppDelegate:NSObject,NSApplicationDelegate {
    weak var state:AppState?
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool { true }
    func applicationWillTerminate(_ notification:Notification){state?.stopAll();LocalVault.shared.lock()}
}
struct PortlaneApp:App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var state=AppState()
    @AppStorage("sidebarVisible") private var sidebar=true
    @AppStorage(ShortcutPreferences.storageKey) private var storedShortcuts = "{}"
    private func shortcut(_ action: ShortcutAction) -> KeyboardShortcut? {
        ShortcutPreferences(stored: storedShortcuts).binding(for: action).keyboardShortcut
    }
    var body:some Scene {
        Window("Portlane",id:"workspace") { WorkspaceView(state:state).onAppear{delegate.state=state;AppAppearance.registerFonts();AppAppearance.applyIcon(UserDefaults.standard.string(forKey:"dockIcon") ?? IconPreference.defaultIcon.rawValue)} }
            .defaultSize(width:1160,height:800)
            .commands {
                CommandGroup(replacing: .appSettings) {
                    SettingsLink { Text("Settings…") }.keyboardShortcut(shortcut(.settings))
                }
                // Remove the competing default Command-W for Close Window. It
                // otherwise survives when Close Terminal Tab is reassigned.
                CommandGroup(replacing: .saveItem) {
                    Button("Close Window") { NSApp.keyWindow?.performClose(nil) }
                }
                CommandGroup(replacing:.newItem){Button("New Local Terminal"){state.open()}.keyboardShortcut(shortcut(.localTerminal));Button("New Connection…"){state.editing=PortlaneCore.Host()}.keyboardShortcut(shortcut(.newConnection))}
                CommandMenu("Workspace") {Button("Quick Connect…"){state.quickConnect=true}.keyboardShortcut(shortcut(.quickConnect));Button(sidebar ? "Hide Sidebar":"Show Sidebar"){sidebar.toggle()}.keyboardShortcut(shortcut(.sidebar));Divider();Button("Split Left / Right"){state.split(sideBySide:true)}.keyboardShortcut(shortcut(.splitHorizontal));Button("Split Top / Bottom"){state.split(sideBySide:false)}.keyboardShortcut(shortcut(.splitVertical));Button("Close Terminal Tab"){state.closeSelected()}.keyboardShortcut(shortcut(.closeTab)).disabled(state.selectedSession == nil)}
                CommandMenu("Serial") { Button("Send Break"){state.selectedSession?.sendBreak()}.disabled(state.selectedSession?.serialReady != true || state.selectedSession?.ended == true) }
                CommandMenu("SFTP") {
                    Button("Upload Selected Items…") {
                        if let files = state.selectedSession?.files { NotificationCenter.default.post(name: .portlaneUpload, object: files) }
                    }.keyboardShortcut(shortcut(.upload))
                        .disabled(state.selectedSession?.files.map { !$0.connected || $0.busy || $0.localSelection.isEmpty } ?? true)
                    Button("Download Selected Items…") {
                        if let files = state.selectedSession?.files { NotificationCenter.default.post(name: .portlaneDownload, object: files) }
                    }.keyboardShortcut(shortcut(.download))
                        .disabled(state.selectedSession?.files.map { !$0.connected || $0.busy || $0.remoteSelection.isEmpty } ?? true)
                }
            }
        Settings { SettingsView(state:state) }
    }
}
