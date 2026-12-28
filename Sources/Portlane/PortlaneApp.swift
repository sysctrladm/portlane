import SwiftUI
import AppKit
import PortlaneCore

@MainActor
final class AppDelegate:NSObject,NSApplicationDelegate {
    weak var state:AppState?
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool { true }
    private var exitConfirmation = ExitConfirmationGate()
    private var lockObserver: NSObjectProtocol?
    func applicationDidFinishLaunching(_ notification: Notification) {
        SoftwareUpdates.shared.startup()
        lockObserver = NotificationCenter.default.addObserver(forName: LocalVault.didLock, object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.state?.clearComposerDrafts()
                if let modal = NSApp.modalWindow { NSApp.abortModal(); modal.orderOut(nil) }
                for window in NSApp.windows where window.isVisible {
                    if let sheet = window.attachedSheet { window.endSheet(sheet, returnCode: .cancel); sheet.orderOut(nil) }
                    _ = window.makeFirstResponder(nil)
                }
                SettingsWindowController.shared.closeForVaultLock()
            }
        }
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let risk = state?.exitRisk
        let modalAvailable = sender.modalWindow == nil && !sender.windows.contains(where: { $0.attachedSheet != nil })
        switch exitConfirmation.request(requiresConfirmation: ConfirmationPreferences.requiresQuitConfirmation(risk: risk), modalAvailable: modalAvailable) {
        case .allow: return .terminateNow
        case .deny: return .terminateCancel
        case .ask:
            guard let risk else { exitConfirmation.reset(); return .terminateCancel }
            // Reject the original request before opening a modal. Only explicit
            // approval can authorize a fresh termination request.
            DispatchQueue.main.async { [weak self, weak sender] in
                guard let self, let sender else { self?.exitConfirmation.reset(); return }
                guard sender.modalWindow == nil, !sender.windows.contains(where: { $0.attachedSheet != nil }) else {
                    self.exitConfirmation.reset(); return
                }
                let accepted = PortlaneModal.confirm(title: "Quit Portlane", message: risk.message,
                                                     action: "Quit Portlane", destructive: true)
                guard self.exitConfirmation.complete(confirmed: accepted) else { return }
                defer { self.exitConfirmation.reset() }
                sender.terminate(nil)
            }
            return .terminateCancel
        }
    }
    func applicationWillTerminate(_ notification:Notification){state?.stopAll();LocalVault.shared.lock();Diagnostics.shared.flush()}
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
    @ObservedObject private var vault = LocalVault.shared
    @AppStorage(ShortcutPreferences.storageKey) private var storedShortcuts = "{}"
    @FocusedValue(\.portlaneWorkspace) private var workspaceFocused
    private var files: FileWorkspace? { vault.unlocked && workspaceFocused == true ? state.selectedSession?.files : nil }
    var body: some Commands {
        CommandMenu("SFTP") {
            Button("Upload Selected Items") {
                if let files { NotificationCenter.default.post(name: .portlaneUpload, object: files) }
            }.keyboardShortcut(ShortcutPreferences(stored: storedShortcuts).binding(for: .upload).keyboardShortcut)
                .disabled(files.map { !$0.connected || $0.busy || $0.localLoading || $0.localSelection.isEmpty } ?? true)
            Button("Download Selected Items") {
                if let files { NotificationCenter.default.post(name: .portlaneDownload, object: files) }
            }.keyboardShortcut(ShortcutPreferences(stored: storedShortcuts).binding(for: .download).keyboardShortcut)
                .disabled(files.map { !$0.connected || $0.busy || $0.localLoading || $0.remoteSelection.isEmpty } ?? true)
            Divider()
            Button(files?.visibility.bothVisible == true ? "Hide Hidden Files in Both Panes" : "Show Hidden Files in Both Panes") {
                guard let files, let window = NSApp.keyWindow,
                      window.sheetParent == nil, window.attachedSheet == nil else { return }
                files.visibility.toggleBoth()
            }
            .keyboardShortcut(ShortcutPreferences(stored: storedShortcuts).binding(for: .hiddenFiles).keyboardShortcut)
            .disabled(files == nil)
        }
    }
}
private struct TabCommands: Commands {
    @ObservedObject var state: AppState
    @ObservedObject private var vault = LocalVault.shared
    @AppStorage(ShortcutPreferences.storageKey) private var stored = "{}"
    @FocusedValue(\.portlaneWorkspace) private var workspaceFocused
    private var enabled: Bool { vault.unlocked && workspaceFocused == true }
    private func shortcut(_ action: ShortcutAction) -> KeyboardShortcut? { ShortcutPreferences(stored: stored).binding(for: action).keyboardShortcut }
    var body: some Commands {
        CommandMenu("Tabs") {
            Button("Duplicate Tab") { state.duplicateSelected() }.keyboardShortcut(shortcut(.duplicateTab)).disabled(!enabled || !state.canDuplicateSelected)
            Divider()
            Button("Next Tab") { state.navigateTab() }.keyboardShortcut(shortcut(.nextTab)).disabled(!enabled || state.activeTabCount < 2)
            Button("Previous Tab") { state.navigateTab(forward: false) }.keyboardShortcut(shortcut(.previousTab)).disabled(!enabled || state.activeTabCount < 2)
            Divider()
            ForEach([ShortcutAction.tab1,.tab2,.tab3,.tab4,.tab5,.tab6,.tab7,.tab8]) { action in
                let number = Int(action.rawValue.dropFirst(3)) ?? 1
                Button(action.title) { state.navigateTab(number: number) }
                    .keyboardShortcut(shortcut(action)).disabled(!enabled || state.activeTabCount < number)
            }
            Button("Last Tab") { state.navigateTab(number: 9) }.keyboardShortcut(shortcut(.lastTab)).disabled(!enabled || state.activeTabCount == 0)
            Divider()
            Button(state.composerOpen ? "Hide Composer" : "Show Composer") { state.composerOpen.toggle() }
                .keyboardShortcut(shortcut(.composer)).disabled(!enabled || state.selectedSession == nil || state.selectedSession?.isSFTP == true)
        }
    }
}
struct PortlaneApp:App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var state=AppState()
    @ObservedObject private var vault=LocalVault.shared
    @AppStorage("sidebarVisible") private var sidebar=true
    @AppStorage(ShortcutPreferences.storageKey) private var storedShortcuts = "{}"
    private func shortcut(_ action: ShortcutAction) -> KeyboardShortcut? {
        ShortcutPreferences(stored: storedShortcuts).binding(for: action).keyboardShortcut
    }
    var body:some Scene {
        Window("Portlane",id:"workspace") { VaultWorkspaceGate(state:state).background(WorkspaceWindowAnchor(state: state).allowsHitTesting(false)).focusedSceneValue(\.portlaneWorkspace, vault.unlocked).onAppear{delegate.state=state;AppAppearance.registerFonts();IconPreference.removeLegacySelection()} }
            .defaultSize(width: WorkspaceWindowLayout.savedSize().width, height: WorkspaceWindowLayout.savedSize().height)
            .commands {
                CommandGroup(replacing: .appSettings) {
                    Button("Check for Updates") { SoftwareUpdates.shared.check(origin: .applicationMenu) }
                    Button("Settings") { SettingsWindowController.shared.show(state: state) }.keyboardShortcut(shortcut(.settings)).disabled(!vault.unlocked)
                    Button("Lock Credential Vault") {vault.lock()}.keyboardShortcut(shortcut(.lockVault)).disabled(!vault.unlocked)
                }
                // Remove the competing default Command-W for Close Window. It
                // otherwise survives when Close Terminal Tab is reassigned.
                CommandGroup(replacing: .saveItem) {
                    Button("Close Window") { NSApp.keyWindow?.performClose(nil) }
                }
                CommandGroup(replacing:.newItem){Button("New Local Terminal"){state.open()}.keyboardShortcut(shortcut(.localTerminal)).disabled(!vault.unlocked);Button("New Connection"){state.editing=state.newHost}.keyboardShortcut(shortcut(.newConnection)).disabled(!vault.unlocked);Button("New Folder"){state.newFolder=true}.disabled(!vault.unlocked)}
                CommandMenu("Workspace") {Button("Quick Connect"){state.quickConnect=true}.keyboardShortcut(shortcut(.quickConnect)).disabled(!vault.unlocked);Button(sidebar ? "Hide Sidebar":"Show Sidebar"){sidebar.toggle()}.keyboardShortcut(shortcut(.sidebar)).disabled(!vault.unlocked);Divider();Button("Split Left / Right"){state.split(sideBySide:true)}.keyboardShortcut(shortcut(.splitHorizontal)).disabled(!vault.unlocked);Button("Split Top / Bottom"){state.split(sideBySide:false)}.keyboardShortcut(shortcut(.splitVertical)).disabled(!vault.unlocked);Button("Close Tab"){state.closeSelected()}.keyboardShortcut(shortcut(.closeTab)).disabled(!vault.unlocked || state.selectedSession == nil || state.pendingCloseRequest != nil)}
                CommandMenu("Serial") { Button("Send Break"){state.selectedSession?.sendBreak()}.disabled(!vault.unlocked || state.selectedSession?.serialReady != true || state.selectedSession?.ended == true) }
                TabCommands(state: state)
                SFTPCommands(state: state)
            }
    }
}
