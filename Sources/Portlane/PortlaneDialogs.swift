import SwiftUI
import PortlaneCore

/// Application-owned modal actions share one geometry and accent policy.
struct PortlaneDialogActions: View {
    let confirmTitle: String
    var cancelTitle: String? = "Cancel"
    var destructive = false
    var enabled = true
    var defaultAction = true
    var cancelIsDefault = false
    let cancel: () -> Void
    let confirm: () -> Void
    @AppStorage(InterfaceThemePreference.key) private var light = InterfaceThemePreference.defaultLight
    @AppStorage("accentColor") private var accent = "54DFBB"
    @FocusState private var focusedAction: Action?
    @State private var pendingAction: Action?
    @State private var pendingKey: KeyEquivalent?
    private enum Action: Hashable { case cancel, confirm }
    var body: some View {
        HStack(spacing: PortlaneDialogMetrics.actionGap) {
            Spacer(minLength: 0)
            if let cancelTitle {
                Button(cancelTitle, action: cancel)
                    .buttonStyle(PortlaneButtonStyle(height: FormMetrics.height, minWidth: PortlaneDialogMetrics.minimumActionWidth))
                    .keyboardShortcut(.cancelAction)
                    .focusable().focused($focusedAction, equals: .cancel)
                    .focusEffectDisabled()
                    .overlay { focusOutline(.cancel) }
                    .onKeyPress(keys: [.return, .space], phases: [.down, .repeat, .up]) { handle($0, action: .cancel) }
                    .onKeyPress(keys: [.tab], phases: .down) { moveFocus($0) }
                    .onKeyPress(keys: [.leftArrow, .rightArrow], phases: .down) { moveArrowFocus($0) }
            }
            confirmButton
        }
        .onAppear {
            if destructive || cancelIsDefault || !defaultAction || cancelTitle == nil {
                focusedAction = cancelTitle == nil ? .confirm : .cancel
            }
        }
        .onChange(of: focusedAction) { _, _ in pendingAction = nil; pendingKey = nil }
        .onExitCommand(perform: cancel)
    }
    private func focusOutline(_ action: Action) -> some View {
        let hex = AppAppearance.accents.contains { $0.1 == accent } ? accent : "54DFBB"
        return RoundedRectangle(cornerRadius: 5)
            .strokeBorder(focusedAction == action ? uiColor(light && hex == "54DFBB" ? "18765E" : hex) : Color.clear, lineWidth: 2)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
    private func handle(_ press: KeyPress, action: Action) -> KeyPress.Result {
        guard press.modifiers.isEmpty else { pendingAction = nil; pendingKey = nil; return .ignored }
        if press.phase == .down { pendingAction = action; pendingKey = press.key }
        if press.phase == .up {
            let activate = pendingAction == action && pendingKey == press.key && focusedAction == action
            pendingAction = nil; pendingKey = nil
            if activate { if action == .cancel { cancel() } else if enabled { confirm() } }
        }
        return .handled
    }
    private func moveFocus(_ press: KeyPress) -> KeyPress.Result {
        guard destructive || cancelIsDefault || !defaultAction else { return .ignored }
        guard press.modifiers.isEmpty || press.modifiers == .shift else { return .ignored }
        // Only wrap between actions in simple confirmations. Reverse Tab
        // from Cancel remains available to preceding form controls.
        if focusedAction == .cancel && press.modifiers.isEmpty && enabled { focusedAction = .confirm; return .handled }
        if focusedAction == .confirm && press.modifiers == .shift && cancelTitle != nil { focusedAction = .cancel; return .handled }
        return .ignored
    }
    private func moveArrowFocus(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isEmpty, focusedAction != nil else { return .ignored }
        pendingAction = nil; pendingKey = nil
        if press.key == .leftArrow, cancelTitle != nil { focusedAction = .cancel }
        if press.key == .rightArrow, enabled { focusedAction = .confirm }
        return .handled
    }
    @ViewBuilder private var confirmButton: some View {
        let button = Button(confirmTitle, action: confirm)
            .portlanePrimaryAction(minWidth: PortlaneDialogMetrics.minimumActionWidth, destructive: destructive)
            .disabled(!enabled)
            .focusable().focused($focusedAction, equals: .confirm)
            .focusEffectDisabled()
            .overlay { focusOutline(.confirm) }
            .onKeyPress(keys: [.return, .space], phases: [.down, .repeat, .up]) { handle($0, action: .confirm) }
            .onKeyPress(keys: [.tab], phases: .down) { moveFocus($0) }
            .onKeyPress(keys: [.leftArrow, .rightArrow], phases: .down) { moveArrowFocus($0) }
        button.keyboardShortcut(defaultAction && !destructive && focusedAction == nil ? .defaultAction : nil)
    }

}

struct PortlaneNewFolderDialog: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var message: String?
    @FocusState private var focused: Bool
    let create: (String) throws -> Void
    init(create: @escaping (String) throws -> Void) { self.create = create }
    var body: some View {
        VStack(alignment: .leading, spacing: PortlanePopupDesign.spacing) {
            PortlanePopupHeader("New Folder")
            TextField("Folder or Nested/Path", text: $name).portlaneField()
                .focused($focused).accessibilityLabel("Folder Name").onSubmit(submit)
            if let message { Text(message).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            PortlaneSurfaceDivider()
            PortlaneDialogActions(confirmTitle: "Create", enabled: !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                cancel: { dismiss() }, confirm: submit)
        }.padding(PortlanePopupDesign.padding).frame(width: 420).portlaneSheetSurface()
            .onAppear { focused = true }
            .onChange(of: name) { _, _ in message = nil }
    }
    private func submit() {
        do { try create(FolderPaths.normalizeNew(name)); dismiss() }
        catch { message = error.localizedDescription }
    }
}

struct PortlaneConfirmationDialog: View {
    let title: String
    let message: String
    let confirmTitle: String
    var destructive = false
    let cancel: () -> Void
    let confirm: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: PortlanePopupDesign.spacing) {
            PortlanePopupHeader(title)
            Text(message)
                .font(.system(size: PortlaneDialogMetrics.bodySize))
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            PortlaneSurfaceDivider()
            PortlaneDialogActions(confirmTitle: confirmTitle, destructive: destructive, defaultAction: false, cancelIsDefault: true, cancel: cancel, confirm: confirm)
        }
        .padding(PortlanePopupDesign.padding)
        .frame(width: PortlaneDialogMetrics.width)
        .portlaneSheetSurface()
        .onExitCommand(perform: cancel)
    }
}

struct PortlaneNoticeDialog: View {
    let title: String
    let message: String
    let close: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: PortlanePopupDesign.spacing) {
            PortlanePopupHeader(title)
            if message.count > 360 || message.filter({ $0 == "\n" }).count > 5 {
                ScrollView { Text(message).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                    .frame(height: 160)
            } else {
                Text(message).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
            PortlaneSurfaceDivider()
            PortlaneDialogActions(confirmTitle: "OK", cancelTitle: nil, cancel: close, confirm: close)
        }.padding(PortlanePopupDesign.padding).frame(width: 440).portlaneSheetSurface()
            .onExitCommand(perform: close)
    }
}

struct PortlaneDeleteHostDialog: View {
    let host: PortlaneCore.Host
    let cancel: () -> Void
    let confirm: (Bool) -> Void
    @AppStorage("deleteHostCredentials") private var defaultRemove = true
    @State private var remove = true
    @State private var hasCredential = false
    var body: some View {
        VStack(alignment: .leading, spacing: PortlanePopupDesign.spacing) {
            PortlanePopupHeader("Delete Host")
            Text("Remove \(host.name) from the workspace? Associated active sessions will close.").fixedSize(horizontal: false, vertical: true)
            if hasCredential {
                Toggle("Remove Saved Credentials From Vault", isOn: $remove).toggleStyle(PortlaneCheckboxStyle())
                Text(remove ? "The saved password will be permanently removed." : "The saved password will remain in the vault.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            PortlaneSurfaceDivider()
            PortlaneDialogActions(confirmTitle: "Delete", destructive: true, defaultAction: false, cancel: cancel,
                                  confirm: { confirm(hasCredential && remove) })
        }.padding(PortlanePopupDesign.padding).frame(width: 460).portlaneSheetSurface()
            .onAppear { remove = defaultRemove; hasCredential = Credentials.mayHaveCredential(host) }
            .onExitCommand(perform: cancel)
    }
}

struct PortlaneDeleteFolderDialog: View {
    let path: String
    let workspace: Workspace
    let cancel: () -> Void
    let confirm: (FolderDeletionMode, Bool) -> Void
    @AppStorage("deleteHostCredentials") private var defaultRemove = true
    @State private var remove = true
    @State private var hasCredential = false
    @State private var mode: FolderDeletionMode = .deleteContents

    private var plan: FolderDeletionPlan? {
        try? FolderDeletionPlan(path: path, mode: mode, from: workspace)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: PortlanePopupDesign.spacing) {
            PortlanePopupHeader("Delete Folder")
            if let plan {
                Text("“\(path)” contains \(plan.containedHosts.count) host(s) and \(plan.subfolderCount) subfolder(s).")
                    .fixedSize(horizontal: false, vertical: true)
                if !plan.containedHosts.isEmpty || plan.subfolderCount > 0 {
                    Picker("Deletion Options", selection: $mode) {
                        Text("Delete Folder and All Contents").tag(FolderDeletionMode.deleteContents)
                        Text("Delete Folder Only and Keep Hosts").tag(FolderDeletionMode.keepHosts)
                    }
                    .pickerStyle(.radioGroup).labelsHidden()
                }
                if hasCredential {
                    Toggle("Remove Saved Credentials From Vault", isOn: Binding(get: { mode == .deleteContents && remove }, set: { remove = $0 }))
                        .toggleStyle(PortlaneCheckboxStyle()).disabled(mode == .keepHosts)
                }
                Text(detail(plan))
                    .font(.caption)
                    .foregroundStyle(mode == .deleteContents ? Color.red : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("That folder no longer exists.").foregroundStyle(.secondary)
            }
            PortlaneSurfaceDivider()
            PortlaneDialogActions(confirmTitle: "Delete", destructive: true, enabled: plan != nil,
                defaultAction: false, cancel: cancel, confirm: { if plan != nil { confirm(mode, mode == .deleteContents && hasCredential && remove) } })
        }
        .padding(PortlanePopupDesign.padding).frame(width: 460).portlaneSheetSurface()
        .onAppear {
            remove = defaultRemove
            hasCredential = ((try? FolderDeletionPlan(path: path, mode: .deleteContents, from: workspace))?.credentialHosts ?? []).contains { Credentials.mayHaveCredential($0) }
        }
        .onExitCommand(perform: cancel)
    }
    private func detail(_ plan: FolderDeletionPlan) -> String {
        if plan.containedHosts.isEmpty && plan.subfolderCount == 0 { return "The empty folder will be removed." }
        if mode == .deleteContents {
            return "All contained hosts and subfolders will be permanently removed. Their SSH, SFTP and serial sessions will close." + (hasCredential ? (remove ? " Saved passwords will be removed from the vault." : " Saved passwords will be retained in the vault.") : "")
        }
        let destination = plan.parent.isEmpty ? "the workspace root" : "“\(plan.parent)”"
        return "The folder and its subfolders will be removed. All contained hosts will move to \(destination), retaining their passwords and active sessions."
    }
}
