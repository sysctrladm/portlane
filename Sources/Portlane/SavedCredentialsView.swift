import SwiftUI
import PortlaneCore

/// Lists metadata only. Never requests kSecReturnData or displays password values.
struct SavedCredentialsView: View {
    @ObservedObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var entries: [SavedCredential] = []
    @State private var search = ""
    @State private var message: String?
    @State private var pending: [SavedCredential] = []
    @State private var bulk = false
    private var active: Set<String> { Set(state.workspace.hosts.filter { $0.serial == nil }.map(\.credentialAccount)) }
    private var unused: [SavedCredential] { guard state.workspaceAvailableForCredentialManagement else { return [] }; return entries.filter { !active.contains($0.account) } }
    private func title(_ entry: SavedCredential) -> String {
        state.workspace.hosts.first { $0.serial == nil && $0.credentialAccount == entry.account }?.name
            ?? entry.label.replacingOccurrences(of: "Portlane - Terminal Credentials: ", with: "", options: .anchored)
                .replacingOccurrences(of: "Portlane: ", with: "", options: .anchored)
    }
    private var filtered: [SavedCredential] {
        entries.filter { search.isEmpty || title($0).localizedCaseInsensitiveContains(search) || (active.contains($0.account) ? "In Use" : "Unused").localizedCaseInsensitiveContains(search) }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Saved Credentials").font(.title2.weight(.semibold))
            Text(state.workspaceAvailableForCredentialManagement ? "\(entries.count) saved credential(s) · \(unused.count) unused" : "Workspace unavailable. Restore it before managing credentials.").foregroundStyle(.secondary)
            TextField("Search Credentials", text: $search).portlaneField()
            if let message { Text(message).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            List(filtered) { entry in
                HStack(spacing: 10) {
                    Image(systemName: "key").foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title(entry)).lineLimit(1)
                        Text(entry.services.contains(Credentials.legacyService) ? (entry.services.contains(Credentials.service) ? "Current and Legacy Entries" : "Legacy Entry") : "Current Entry").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(!state.workspaceAvailableForCredentialManagement ? "Unknown" : active.contains(entry.account) ? "In Use" : "Unused").foregroundStyle(.secondary).font(.caption)
                    Button("Remove…") { bulk = false; pending = [entry] }.disabled(!state.workspaceAvailableForCredentialManagement)
                }
            }.frame(minHeight: 190).disabled(!pending.isEmpty)
            if !pending.isEmpty {
                Divider()
                Text(bulk ? "Remove \(pending.count) unused credential(s)?" : "Remove the saved credential for “\(title(pending[0]))”?").font(.headline)
                Text("This permanently removes the selected Portlane Keychain entries, not host profiles. You may need to enter a password again.").font(.caption).foregroundStyle(.secondary)
                PortlaneDialogActions(confirmTitle: "Remove", destructive: true, defaultAction: false,
                    cancel: { pending = [] }, confirm: removePending)
            } else {
                HStack {
                    Button("Refresh", action: refresh)
                    Button("Remove Unused Credentials…") { bulk = true; pending = unused }.disabled(unused.isEmpty)
                    Spacer()
                    Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                }
            }
        }.padding(22).frame(width: 600, height: 490)
            .buttonStyle(PortlaneButtonStyle(height: FormMetrics.height))
            .onAppear(perform: refresh)
    }
    private func refresh() {
        do { entries = try Credentials.list(); message = nil }
        catch { entries = []; message = error.localizedDescription }
    }
    private func removePending() {
        let targets = pending; pending = []
        guard state.workspaceAvailableForCredentialManagement else { message = "Restore the workspace before removing credentials."; return }
        var failures = 0
        for entry in targets where !bulk || !active.contains(entry.account) {
            do { try Credentials.removeAccount(entry.account) } catch { failures += 1 }
        }
        refresh()
        if failures > 0 { message = "Could not remove \(failures) credential(s). Check Keychain Access and try again." }
    }
}
