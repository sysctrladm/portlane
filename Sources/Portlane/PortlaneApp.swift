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
        Window("Portlane",id:"workspace") { WorkspaceView(state:state).onAppear{delegate.state=state;AppAppearance.registerFonts();AppAppearance.applyIcon(UserDefaults.standard.string(forKey:"dockIcon") ?? "Command Key")} }
            .defaultSize(width:1160,height:800)
            .commands {
                CommandGroup(replacing:.newItem){Button("New Local Terminal"){state.open()}.keyboardShortcut("t",modifiers:.command);Button("New SSH Host…"){state.editing=PortlaneCore.Host()}.keyboardShortcut("n",modifiers:[.command,.shift])}
                CommandMenu("Workspace") {Button("Quick Connect…"){state.quickConnect=true}.keyboardShortcut("k",modifiers:.command);Button(sidebar ? "Hide Sidebar":"Show Sidebar"){sidebar.toggle()}.keyboardShortcut("b",modifiers:.command);Divider();Button("Split Left / Right"){state.split(sideBySide:true)}.keyboardShortcut("d",modifiers:.command);Button("Split Top / Bottom"){state.split(sideBySide:false)}.keyboardShortcut("d",modifiers:[.command,.shift]);Button("Close Terminal Tab"){state.closeSelected()}.keyboardShortcut("w",modifiers:.command).disabled(state.selectedSession == nil)}
            }
        Settings { SettingsView(state:state) }
    }
}
