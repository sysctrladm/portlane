import SwiftUI
import AppKit
import PortlaneCore

struct SSHKeyPreferences: View {
    @AppStorage(SSHKeyFiles.defaultKey) private var defaultPath = ""
    @State private var paths = SSHKeyFiles.paths()
    @State private var message: String?
    private var choices: [(String, String)] {
        [("", "None")] + Array(Set(paths + [defaultPath]).subtracting([""])).sorted().map { ($0, $0) }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Default Key File").font(.headline)
            FormRow("Default Key") {
                FormChoice<String>(title: "Default Key File", selection: $defaultPath, options: choices)
            }
            Text("Hosts using Default Key File inherit this selection on their next connection. Existing sessions are unchanged.").font(.caption).foregroundStyle(.secondary)
            PortlaneSurfaceDivider()
            HStack {
                Text("Local Key Files").font(.headline)
                Spacer()
                Button("Add Local Key File", action: add)
            }
            if paths.isEmpty { Text("No local key files added.").foregroundStyle(.secondary) }
            ForEach(paths, id: \.self) { path in
                HStack {
                    PortlaneIcon(glyph: .file, color: .secondary)
                    VStack(alignment: .leading) {
                        Text(URL(fileURLWithPath: path).lastPathComponent)
                        Text(path).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        if (try? SSHKeyFiles.validateReadable(path)) == nil {
                            Text("Missing or unreadable").font(.caption).foregroundStyle(.red)
                        }
                    }
                    Spacer()
                    if path == defaultPath { Text("Default").font(.caption).foregroundStyle(.secondary) }
                    Button("Remove") { remove(path) }.help("Remove reference only; the original file is not deleted.")
                }
                PortlaneSurfaceDivider()
            }
            Text("Only local file paths are saved. Private keys stay in their original location. OpenSSH prompts for encrypted key passphrases.").font(.caption).foregroundStyle(.secondary)
            if let message { Text(message).font(.caption).foregroundStyle(.red) }
        }
    }
    private func add() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true; panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true; panel.showsHiddenFiles = true
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".ssh")
        guard panel.runModal() == .OK else { return }
        do {
            let selected = panel.urls.map(\.path)
            for path in selected { try SSHKeyFiles.validateReadable(path) }
            paths = Array(Set(paths + selected)).sorted()
            UserDefaults.standard.set(paths, forKey: SSHKeyFiles.listKey)
            message = nil
        } catch { message = error.localizedDescription }
    }
    private func remove(_ path: String) {
        paths.removeAll { $0 == path }
        if defaultPath == path { defaultPath = "" }
        UserDefaults.standard.set(paths, forKey: SSHKeyFiles.listKey)
    }
}
