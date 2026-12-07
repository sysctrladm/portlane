import SwiftUI
import PortlaneCore

/// Application-owned modal actions share one geometry and accent policy.
struct PortlaneDialogActions: View {
    let confirmTitle: String
    var cancelTitle: String? = "Cancel"
    var destructive = false
    var enabled = true
    var defaultAction = true
    let cancel: () -> Void
    let confirm: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            Spacer(minLength: 0)
            if let cancelTitle {
                Button(cancelTitle, action: cancel)
                    .buttonStyle(PortlaneButtonStyle(height: FormMetrics.height, minWidth: 112))
                    .keyboardShortcut(.cancelAction)
            }
            confirmButton
        }
    }
    @ViewBuilder private var confirmButton: some View {
        if defaultAction && !destructive {
            Button(confirmTitle, action: confirm)
                .portlanePrimaryAction(minWidth: 112).keyboardShortcut(.defaultAction).disabled(!enabled)
        } else {
            Button(confirmTitle, action: confirm)
                .portlanePrimaryAction(minWidth: 112, destructive: destructive).disabled(!enabled)
        }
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
        VStack(alignment: .leading, spacing: 14) {
            Text("New Folder").font(.title2.weight(.semibold))
            TextField("Folder or nested/path", text: $name).portlaneField()
                .focused($focused).accessibilityLabel("Folder name").onSubmit(submit)
            if let message { Text(message).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            PortlaneDialogActions(confirmTitle: "Create", enabled: !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                cancel: { dismiss() }, confirm: submit)
        }.padding(22).frame(width: 420)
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
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.title2.weight(.semibold))
            Text(message).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            PortlaneDialogActions(confirmTitle: confirmTitle, destructive: destructive, defaultAction: false, cancel: cancel, confirm: confirm)
        }.padding(22).frame(width: 440)
    }
}

struct PortlaneNoticeDialog: View {
    let title: String
    let message: String
    let close: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.title2.weight(.semibold))
            if message.count > 360 || message.filter({ $0 == "\n" }).count > 5 {
                ScrollView { Text(message).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                    .frame(height: 160)
            } else {
                Text(message).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
            PortlaneDialogActions(confirmTitle: "OK", cancelTitle: nil, cancel: close, confirm: close)
        }.padding(22).frame(width: 440)
            .onExitCommand(perform: close)
    }
}
