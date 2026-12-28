import SwiftUI
import AppKit
import PortlaneCore

/// Application-owned modal actions share one geometry and accent policy.
struct PortlaneDialogActions: View {
    let confirmTitle: String
    var cancelTitle: String? = "Cancel"
    var destructive = false
    var enabled = true
    var defaultAction = true
    var cancelIsDefault = false
    var alternateTitle: String? = nil
    var alternateEnabled = true
    var alternate: (() -> Void)? = nil
    let cancel: () -> Void
    let confirm: () -> Void
    @AppStorage(InterfaceThemePreference.key) private var light = InterfaceThemePreference.defaultLight
    @AppStorage("accentColor") private var accent = "54DFBB"
    @FocusState private var focusedAction: Action?
    @State private var pendingAction: Action?
    @State private var pendingKey: KeyEquivalent?
    private enum Action: Hashable { case cancel, alternate, confirm }
    var body: some View {
        HStack(spacing: PortlaneDialogMetrics.actionGap) {
            if alternateTitle == nil { Spacer(minLength: 0) }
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
            if let alternateTitle {
                Spacer(minLength: 0)
                Button(alternateTitle) { alternate?() }
                    .buttonStyle(PortlaneButtonStyle(height: FormMetrics.height, minWidth: PortlaneDialogMetrics.minimumActionWidth))
                    .disabled(!alternateEnabled)
                    .focusable().focused($focusedAction, equals: .alternate)
                    .focusEffectDisabled().overlay { focusOutline(.alternate) }
                    .onKeyPress(keys: [.return, .space], phases: [.down, .repeat, .up]) { handle($0, action: .alternate) }
                    .onKeyPress(keys: [.tab], phases: .down) { moveFocus($0) }
                    .onKeyPress(keys: [.leftArrow, .rightArrow], phases: .down) { moveArrowFocus($0) }
            }
            confirmButton
        }
        .background(DialogArrowBridge { backwards in
            guard focusedAction != nil else { return false }
            navigate(backwards: backwards)
            return true
        })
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
            if activate {
                switch action {
                case .cancel: cancel()
                case .alternate: if alternateEnabled { alternate?() }
                case .confirm: if enabled { confirm() }
                }
            }
        }
        return .handled
    }
    private func moveFocus(_ press: KeyPress) -> KeyPress.Result {
        guard destructive || cancelIsDefault || !defaultAction else { return .ignored }
        guard press.modifiers.isEmpty || press.modifiers == .shift else { return .ignored }
        let actions = eligibleActions
        guard let current = focusedAction, let index = actions.firstIndex(of: current) else { return .ignored }
        let next = index + (press.modifiers == .shift ? -1 : 1)
        guard actions.indices.contains(next) else { return .ignored }
        focusedAction = actions[next]
        return .handled
    }
    private var eligibleActions: [Action] {
        var actions: [Action] = []
        if cancelTitle != nil { actions.append(.cancel) }
        if alternateTitle != nil && alternateEnabled { actions.append(.alternate) }
        if enabled { actions.append(.confirm) }
        return actions
    }
    private func navigate(backwards: Bool) {
        pendingAction = nil; pendingKey = nil
        let actions = eligibleActions
        guard let current = focusedAction, let index = actions.firstIndex(of: current) else { return }
        let next = index + (backwards ? -1 : 1)
        if actions.indices.contains(next) { focusedAction = actions[next] }
    }
    private func moveArrowFocus(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isEmpty, focusedAction != nil else { return .ignored }
        navigate(backwards: press.key == .leftArrow)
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

/// Route unmodified arrows before AppKit's default focus movement, only in
/// the window containing this action row and only while an action has focus.
private struct DialogArrowBridge: NSViewRepresentable {
    let navigate: (Bool) -> Bool
    final class Coordinator {
        var monitor: Any?
        var navigate: (Bool) -> Bool = { _ in false }
        weak var view: NSView?
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        let coordinator = context.coordinator
        coordinator.view = view
        coordinator.navigate = navigate
        coordinator.monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak coordinator] event in
            guard let coordinator, let window = coordinator.view?.window,
                  event.window === window, window.isKeyWindow,
                  !(window.firstResponder is NSTextView),
                  event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
                  [123, 124].contains(event.keyCode) else { return event }
            return coordinator.navigate(event.keyCode == 123) ? nil : event
        }
        return view
    }
    func updateNSView(_ nsView: NSView, context: Context) { context.coordinator.navigate = navigate }
    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        if let monitor = coordinator.monitor { NSEvent.removeMonitor(monitor) }
        coordinator.monitor = nil
    }
}

struct PortlaneNewFolderDialog: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var message: String?
    @FocusState private var focused: Bool
    let create: (String) throws -> Void
    let editing: Bool
    init(name: String = "", editing: Bool = false, create: @escaping (String) throws -> Void) {
        _name = State(initialValue: name); self.editing = editing; self.create = create
    }
    var body: some View {
        VStack(alignment: .leading, spacing: PortlanePopupDesign.spacing) {
            PortlanePopupHeader(editing ? "Edit Folder" : "New Folder")
            TextField(editing ? "Folder Name" : "Folder or Nested/Path", text: $name.singleLine()).lineLimit(1).portlaneField()
                .focused($focused).accessibilityLabel("Folder Name").onSubmit(submit)
            if let message { Text(message).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            PortlaneSurfaceDivider()
            PortlaneDialogActions(confirmTitle: editing ? "Save" : "Create", enabled: !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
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
