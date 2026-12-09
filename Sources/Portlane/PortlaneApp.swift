import SwiftUI
import AppKit
import PortlaneCore

@MainActor
final class AppDelegate:NSObject,NSApplicationDelegate {
    weak var state:AppState?
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool { true }
    private var confirmingExit = false
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !confirmingExit else { return .terminateCancel }
        guard let risk = state?.exitRisk, risk.requiresConfirmation else { return .terminateNow }
        // Do not open a second modal over a credential or transfer dialog.
        guard sender.modalWindow == nil, !sender.windows.contains(where: { $0.attachedSheet != nil }) else {
            NSSound.beep(); return .terminateCancel
        }
        confirmingExit = true
        defer { confirmingExit = false }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Quit Portlane?"
        alert.informativeText = risk.message
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Quit Portlane")
        alert.buttons[0].keyEquivalent = "\r"
        alert.buttons[1].keyEquivalent = ""
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }
    func applicationWillTerminate(_ notification:Notification){state?.stopAll();LocalVault.shared.lock()}
}
private struct PortlaneWorkspaceFocusKey: FocusedValueKey {
    typealias Value = Bool
}
private extension FocusedValues {
    var portlaneWorkspace: Bool? {
        get { self[PortlaneWorkspaceFocusKey.self] }
        set { self[PortlaneWorkspaceFocusKey.self] = newValue }
    }
}
private struct SFTPCommands: Commands {
    @ObservedObject var state: AppState
    @AppStorage(ShortcutPreferences.storageKey) private var storedShortcuts = "{}"
    @FocusedValue(\.portlaneWorkspace) private var workspaceFocused
    private var files: FileWorkspace? { workspaceFocused == true ? state.selectedSession?.files : nil }
    var body: some Commands {
        CommandMenu("SFTP") {
            Button("Upload Selected Items…") {
                if let files { NotificationCenter.default.post(name: .portlaneUpload, object: files) }
            }.keyboardShortcut(ShortcutPreferences(stored: storedShortcuts).binding(for: .upload).keyboardShortcut)
                .disabled(files.map { !$0.connected || $0.busy || $0.localLoading || $0.localSelection.isEmpty } ?? true)
            Button("Download Selected Items…") {
                if let files { NotificationCenter.default.post(name: .portlaneDownload, object: files) }
            }.keyboardShortcut(ShortcutPreferences(stored: storedShortcuts).binding(for: .download).keyboardShortcut)
                .disabled(files.map { !$0.connected || $0.busy || $0.localLoading || $0.remoteSelection.isEmpty } ?? true)
            Divider()
            Button(files?.showHiddenFiles == true ? "Hide Hidden Files" : "Show Hidden Files") {
                guard let files, let window = NSApp.keyWindow,
                      window.sheetParent == nil, window.attachedSheet == nil else { return }
                files.showHiddenFiles.toggle()
            }
            .keyboardShortcut(ShortcutPreferences(stored: storedShortcuts).binding(for: .hiddenFiles).keyboardShortcut)
            .disabled(files == nil)
        }
    }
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
        Window("Portlane",id:"workspace") { WorkspaceView(state:state).background(WorkspaceWindowAnchor(state: state).allowsHitTesting(false)).focusedSceneValue(\.portlaneWorkspace, true).onAppear{delegate.state=state;AppAppearance.registerFonts();IconPreference.removeLegacySelection()} }
            .defaultSize(width: WorkspaceWindowLayout.savedSize().width, height: WorkspaceWindowLayout.savedSize().height)
            .commands {
                CommandGroup(replacing: .appSettings) {
                    Button("Settings…") { SettingsWindowController.shared.show(state: state) }.keyboardShortcut(shortcut(.settings))
                }
                // Remove the competing default Command-W for Close Window. It
                // otherwise survives when Close Terminal Tab is reassigned.
                CommandGroup(replacing: .saveItem) {
                    Button("Close Window") { NSApp.keyWindow?.performClose(nil) }
                }
                CommandGroup(replacing:.newItem){Button("New Local Terminal"){state.open()}.keyboardShortcut(shortcut(.localTerminal));Button("New Connection"){state.editing=PortlaneCore.Host()}.keyboardShortcut(shortcut(.newConnection));Button("New Folder"){state.newFolder=true}}
                CommandMenu("Workspace") {Button("Quick Connect…"){state.quickConnect=true}.keyboardShortcut(shortcut(.quickConnect));Button(sidebar ? "Hide Sidebar":"Show Sidebar"){sidebar.toggle()}.keyboardShortcut(shortcut(.sidebar));Divider();Button("Split Left / Right"){state.split(sideBySide:true)}.keyboardShortcut(shortcut(.splitHorizontal));Button("Split Top / Bottom"){state.split(sideBySide:false)}.keyboardShortcut(shortcut(.splitVertical));Button("Close Tab"){state.closeSelected()}.keyboardShortcut(shortcut(.closeTab)).disabled(state.selectedSession == nil || state.pendingCloseRequest != nil)}
                CommandMenu("Serial") { Button("Send Break"){state.selectedSession?.sendBreak()}.disabled(state.selectedSession?.serialReady != true || state.selectedSession?.ended == true) }
                SFTPCommands(state: state)
            }
    }
}
