import SwiftUI
import AppKit
import UniformTypeIdentifiers
import PortlaneCore

struct HostEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var host: PortlaneCore.Host
    @State private var portText: String
    let original: PortlaneCore.Host
    let duplicateSource: PortlaneCore.Host?
    let invalidLegacyIdentity: Bool
    @State private var folders: [String]
    let createFolder: (String) throws -> Void
    @State private var creatingFolder = false
    @State private var confirmingSerialTest = false
    let save: (PortlaneCore.Host) throws -> Void
    let connect: (PortlaneCore.Host) -> Void
    @StateObject private var connectionTest = HostConnectionTest()
    @State private var password = ""
    @State private var remember = false
    @State private var hadPassword = false
    @State private var message: String?
    init(host: PortlaneCore.Host, duplicateSource: PortlaneCore.Host? = nil, folders: [String], createFolder: @escaping (String) throws -> Void, save: @escaping (PortlaneCore.Host) throws -> Void, connect: @escaping (PortlaneCore.Host) -> Void) {
        original = host; self.duplicateSource = duplicateSource; _folders = State(initialValue: folders); self.createFolder = createFolder; self.save = save; self.connect = connect
        var draft = host
        if draft.authentication == nil { draft.authentication = draft.authMode }
        let invalid = draft.serial == nil && !draft.identityFile.isEmpty && (draft.authMode == .automatic || draft.authMode == .key) && (try? SSHKeyFiles.validateReadable(draft.identityFile)) == nil
        invalidLegacyIdentity = invalid
        if invalid { draft.identityFile = "" }
        if draft.authMode == .automatic && !draft.identityFile.isEmpty { draft.authentication = .key }
        _host = State(initialValue:draft)
        _portText = State(initialValue: String(draft.port))
    }
    private var connectionType: Binding<String> {
        Binding(get:{host.serial == nil ? "SSH" : "Serial"},set:{ value in
            if value == "Serial" { host.serial = SerialDevices.defaults() } else { host.serial = nil }
        })
    }
    private var serialBinding: Binding<SerialProfile> {
        Binding(get:{host.serial ?? SerialDevices.defaults()},set:{host.serial=$0})
    }
    private var auth: Binding<Authentication> { Binding(get:{host.authMode},set:{host.authentication=$0}) }
    private var eligible: Bool { [.password, .automatic].contains(host.authMode) && !host.username.trimmingCharacters(in:.whitespaces).isEmpty && host.jumpHost.isEmpty }
    private func hasMatchingCredential(_ candidate: PortlaneCore.Host) -> Bool {
        hadPassword && original.credentialAccount == candidate.credentialAccount
    }
    private var canKeep: Bool {
        // Compare the actual draft endpoint, including the visible port text.
        guard let candidate = try? normalized(forTest: true) else { return false }
        return hasMatchingCredential(candidate)
    }
    private var canTest: Bool {
        !connectionTest.running && (try? normalized(forTest: true)) != nil
    }
    private var canSave: Bool { !connectionTest.running && (try? normalized()) != nil }
    // Keep each section and generic choice separately type-checked by Swift.
    private var themeSelection: Binding<String> {
        Binding(get: { host.terminalTheme ?? "Default" }, set: { host.terminalTheme = $0 == "Default" ? nil : $0 })
    }
    private var fontSelection: Binding<String> {
        Binding(get: { host.terminalFont ?? "Default" }, set: { host.terminalFont = $0 == "Default" ? nil : $0 })
    }
    private var fontSizeSelection: Binding<Double> {
        Binding(get: { host.terminalFontSize ?? 0 }, set: { host.terminalFontSize = $0 == 0 ? nil : $0 })
    }
    private var themeOptions: [(String, String)] {
        let builtIn: [(String, String)] = TerminalPalette.all.map { ($0.name, $0.name) }
        return [("Default", "Default")] + builtIn + [("Custom", "Custom")]
    }
    private var fontOptions: [(String, String)] {
        let installed: [(String, String)] = AppAppearance.fonts.map { ($0, $0) }
        return [("Default", "Default")] + installed
    }
    private var fontSizeOptions: [(Double, String)] {
        let sizes: [(Double, String)] = (10...24).map { (Double($0), "\($0) pt") }
        return [(0.0, "Default")] + sizes
    }
    private var authenticationOptions: [(Authentication, String)] {
        Authentication.allCases.map { ($0, $0.title) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PortlanePopupHeader(duplicateSource != nil ? (host.serial == nil ? "Duplicate SSH Host" : "Duplicate Serial Connection") : original.name.isEmpty ? (host.serial == nil ? "New SSH Host" : "New Serial Connection") : (host.serial == nil ? "Edit SSH Host" : "Edit Serial Connection"))
                .padding(.horizontal, PortlanePopupDesign.padding).padding(.top, PortlanePopupDesign.padding).padding(.bottom, 14)
            ScrollView {
                editorContent.padding(.horizontal, PortlanePopupDesign.padding).padding(.bottom, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .disabled(connectionTest.running)
            }
            if let message {
                Text(message).font(.caption).foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, PortlanePopupDesign.padding).padding(.top, 6)
            }
            PortlaneSurfaceDivider().padding(.horizontal, PortlanePopupDesign.padding)
            editorActions.padding(PortlanePopupDesign.padding)
        }
        .frame(width: 600, height: 630)
        .buttonStyle(PortlaneButtonStyle(height: 34))
        .sheet(isPresented: $creatingFolder) {
            PortlaneNewFolderDialog { name in
                try createFolder(name)
                folders.append(name)
                host.folder = name
            }
        }
        .sheet(isPresented:$confirmingSerialTest){
            PortlaneConfirmationDialog(title:"Test Serial Port?",message:"Opening this serial device can toggle DTR/RTS or reset attached equipment. Test only if it is safe to do so. No remote command is sent.",confirmTitle:"Test Port",cancel:{confirmingSerialTest=false},confirm:{confirmingSerialTest=false;testConnection()})
        }
        .onAppear { hadPassword = original.serial == nil && Credentials.mayHaveCredential(original); remember = original.rememberPassword ?? true }
        .onDisappear { connectionTest.reset() }
        .onChange(of: host) { _, _ in connectionTest.reset() }
        .onChange(of: portText) { _, _ in connectionTest.reset() }
        .onChange(of: password) { _, _ in connectionTest.reset() }
        .onChange(of: remember) { _, _ in connectionTest.reset() }
    }

    private var editorContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            if original.name.isEmpty {
                FormRow("Connection Type") { FormChoice(title:"Connection Type",selection:connectionType,options:[("SSH","SSH"),("Serial","Serial")]) }
            }
            if host.serial != nil {
                FormRow("Display Name") { TextField("Display Name",text:$host.name.singleLine(.spaces)).lineLimit(1).portlaneField() }
                SerialParameters(profile:serialBinding)
                folderRow
            } else {
                connectionSection
                PortlaneSurfaceDivider().padding(.vertical, 4)
                authenticationSection
                PortlaneSurfaceDivider().padding(.vertical, 4)
                advancedSection
            }
            PortlaneSurfaceDivider().padding(.vertical, 4)
            appearanceSection
        }
    }

    private var connectionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Connection").font(.headline)
            FormRow("Display Name") { TextField("Display Name", text: $host.name.singleLine(.spaces)).lineLimit(1).portlaneField() }
            FormRow("Hostname / IP") { TextField("Hostname / IP", text: $host.address.singleLine()).lineLimit(1).portlaneField() }
            portRow
            FormRow("Username") { TextField("Username", text: $host.username.singleLine()).lineLimit(1).portlaneField() }
            folderRow
        }
    }

    private var portRow: some View {
        FormRow("Port") {
            TextField("Port", text: $portText.singleLine(.digits)).lineLimit(1)
                .portlaneField().accessibilityLabel("Port")
        }
    }

    private var folderOptions: [(String, String)] {
        [("", "No Folder")] + FolderPaths.all(folders + [host.folder]).map { ($0, $0) }
    }
    private var folderRow: some View {
        FormRow("Folder") {
            FormChoice<String>(title: "Folder", selection: $host.folder, options: folderOptions,
                extraTitle: "New Folder", extraAction: { creatingFolder = true })
        }
    }

    private var authenticationSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Authentication").font(.headline)
            FormRow("Method") {
                FormChoice<Authentication>(title: "Authentication Method", selection: auth, options: authenticationOptions)
            }
            if invalidLegacyIdentity {
                Text("An invalid identity file reference was hidden. Choose the correct authentication method and re-enter your credential if needed.").font(.caption).foregroundStyle(.secondary)
            }
            if host.authMode == .password || host.authMode == .automatic {
                passwordFields
                if host.authMode == .automatic {
                    Text("Use SSH configuration, available keys and agent identities, with password fallback when permitted. Saved passwords require direct standard-trust connections.").font(.caption).foregroundStyle(.secondary)
                }
            } else if host.authMode == .defaultKey {
                Text(SSHKeyFiles.configuredDefault().isEmpty ? "Choose a default key in Settings → SSH Keys." : SSHKeyFiles.configuredDefault()).font(.caption).foregroundStyle(.secondary)
            } else if host.authMode == .key {
                identityFields
            } else {
                Text("Use identities from the system SSH agent. The agent must already be available to Portlane.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var passwordFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            FormRow("Password") {
                SecureField("Optional Password", text: $password.singleLine()).lineLimit(1)
                    .portlaneField().accessibilityLabel("Password")
            }
            Toggle("Save Password In Local Vault", isOn: $remember).toggleStyle(PortlaneCheckboxStyle()).disabled(!eligible)
            Text(eligible ? "Saving this host replaces its stored password immediately. Automatic mode saves passwords entered here only; Password mode can also save after successful authentication. Turn saving off for keyboard-interactive or MFA connections. Test Connection does not save passwords." : "Automatic password entry requires a username and a direct connection. For jump hosts, enter passwords interactively.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var identityFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            if host.authMode == .key && !SSHKeyFiles.paths().isEmpty {
                FormRow("Local Key") {
                    FormChoice<String>(title: "Local Key File", selection: $host.identityFile, options: Array(Set(SSHKeyFiles.paths() + [host.identityFile])).sorted().map { ($0, $0.isEmpty ? "Choose a Key" : $0) })
                }
            }
            FormRow("Identity File") {
                FormAccessoryField(title: "Identity File", placeholder: "Private Key Path", text: $host.identityFile) {
                    FormBrowseButton(title: "Choose Private Key File", symbol: .file, action: chooseKey)
                }
            }
            Text("OpenSSH prompts for key passphrases.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var advancedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Advanced").font(.headline)
            FormRow("Jump Host") {
                TextField("Optional", text: $host.jumpHost.singleLine()).lineLimit(1).portlaneField().accessibilityLabel("Jump Host")
            }
        }
    }

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Terminal Appearance").font(.headline)
            FormRow("Theme") {
                FormChoice<String>(title: "Host Theme", selection: themeSelection, options: themeOptions)
            }
            FormRow("Font") {
                FormChoice<String>(title: "Host Font", selection: fontSelection, options: fontOptions)
            }
            FormRow("Font Size") {
                FormChoice<Double>(title: "Host Font Size", selection: fontSizeSelection, options: fontSizeOptions)
            }
        }
    }

    private var editorActions: some View {
        HStack {
            Button(host.serial == nil ? "Test Connection" : "Test Port") { if host.serial == nil {testConnection()} else {confirmingSerialTest=true} }
                .disabled(!canTest)
                .help(host.serial == nil ? "Verify SSH authentication without opening a terminal or running a remote command." : "Check whether the serial device can be opened and configured. This does not test the remote console.")
            testIndicator
            Spacer(minLength: 8)
            Button("Cancel") { connectionTest.reset(); dismiss() }.buttonStyle(PortlaneButtonStyle(height: FormMetrics.height, minWidth: 70)).keyboardShortcut(.cancelAction)
            Button("Save") { saveHost() }.buttonStyle(PortlaneButtonStyle(height: FormMetrics.height, minWidth: 70)).keyboardShortcut(.defaultAction)
                .disabled(!canSave)
            Button("Save & Connect") { saveHost(andConnect: true) }.portlanePrimaryAction(minWidth: 112)
                .keyboardShortcut(.return, modifiers: .command).disabled(!canSave)
        }
    }
    @ViewBuilder private var testIndicator: some View {
        switch connectionTest.result {
        case .idle: EmptyView()
        case .testing:
            HStack(spacing: 5) { ProgressView().controlSize(.small); Text("Testing…").font(.caption) }
                .foregroundStyle(.secondary)
        case .success:
            Label { Text("Success") } icon: { PortlaneIcon(glyph: .checkCircle, color: .green) }.font(.caption).foregroundStyle(Color.green)
        case .failed(let detail):
            Label { Text("Failed") } icon: { PortlaneIcon(glyph: .closeCircle, color: .red) }.font(.caption).foregroundStyle(Color.red)
                .help(detail).accessibilityHint(detail)
        }
    }
    private func chooseKey() {
        let p = NSOpenPanel(); p.canChooseFiles=true; p.canChooseDirectories=false; p.allowsMultipleSelection=false; p.showsHiddenFiles=true; p.directoryURL=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".ssh")
        if p.runModal() == .OK, let u=p.url { host.identityFile=u.path }
    }
    private func normalized(forTest: Bool = false) throws -> PortlaneCore.Host {
        if host.serial != nil {
            var h=host;h.name=h.name.trimmingCharacters(in:.whitespacesAndNewlines)
            if forTest && h.name.isEmpty { h.name="Serial test" }
            h.address="";h.username="";h.identityFile="";h.jumpHost="";h.authentication=nil
            try h.validate();return h
        }
        var h = try HostDraftValidation.normalized(host, portText: portText, forTest: forTest)
        if h.authMode != .key { h.identityFile = "" }
        if h.authMode == .key { try SSHKeyFiles.validateReadable(h.identityFile) }
        if forTest { try SSHKeyFiles.validateSelection(h, defaultKeyFile: SSHKeyFiles.configuredDefault()) }
        return h
    }
    private func testConnection() {
        guard canTest else { return }
        do {
            message = nil
            let h = try normalized(forTest: true)
            if let p=h.serial { connectionTest.startSerial(p);return }
            let temporary = h.passwordPrompt != nil && !password.isEmpty ? password : nil
            connectionTest.start(host: h, password: temporary, useSaved: remember && hasMatchingCredential(h))
        } catch { connectionTest.fail(error.localizedDescription) }
    }
    private func saveHost(andConnect: Bool = false) {
        guard canSave else { return }
        do {
            var h = try normalized()
            h.rememberPassword=h.passwordPrompt != nil && remember
            var candidate = password
            if candidate.isEmpty, h.rememberPassword == true, let source = duplicateSource,
               source.fingerprint == h.fingerprint, source.passwordPrompt != nil, source.rememberPassword != false,
               Credentials.mayHaveCredential(source) {
                guard try LocalVault.shared.ensureUnlocked(createIfMissing:false) else { throw VaultUnlockError.cancelled }
                candidate = try LocalVault.shared.password(source.credentialAccount) ?? ""
            }
            let savePassword = h.rememberPassword == true && !candidate.isEmpty
            if savePassword && !PendingHostPasswords.valid(candidate) {throw HostError.invalid("Passwords must be at most 4096 UTF-8 bytes without line breaks or NUL.")}
            let retire = duplicateSource == nil && !original.name.isEmpty && original.serial == nil && (original.credentialAccount != h.credentialAccount || h.rememberPassword == false)
            try save(h)
            if retire {do{try Credentials.remove(original)}catch{message="Host saved, but obsolete vault credential cleanup failed. \(error.localizedDescription)";return}}
            if savePassword {try Credentials.saveExplicitPassword(candidate,for:h)}
            password=""
            if andConnect { connect(h) }
            dismiss()
        } catch { message=error.localizedDescription }
    }
}
struct SettingsView: View {
    @ObservedObject var state:AppState
    let close: () -> Void
    @AppStorage(InterfaceThemePreference.key) private var light = InterfaceThemePreference.defaultLight
    @AppStorage("sidebarVisible") private var sidebar = true
    @AppStorage("accentColor") private var accent = "54DFBB"
    @AppStorage("sftpLocalDirectory") private var localDirectory = NSHomeDirectory()
    @AppStorage("sftpMaxDownloadGiB") private var sftpMaxDownloadGiB=100
    @AppStorage(SFTPTransferDisplay.storageKey) private var storedTransferDisplay = SFTPTransferDisplay.defaultMode.rawValue
    @AppStorage("sidebarWidth") private var width = 230.0
    @AppStorage(ConfirmationPreferences.quitKey) private var confirmQuit = ConfirmationPreferences.defaultEnabled
    @AppStorage(ConfirmationPreferences.closeKey) private var confirmClose = ConfirmationPreferences.defaultEnabled
    @AppStorage("confirmMultilinePaste") private var confirmMultilinePaste=true
    @AppStorage("allowAgentForwarding") private var agentForwarding=false
    @AppStorage("allowX11Forwarding") private var x11Forwarding=false
    @AppStorage("allowConfiguredForwarding") private var configuredForwarding=false
    @State private var managingTrustedHosts = false
    @State private var confirmingReset = false
    @State private var configurationToRestore: ConfigurationReset.Snapshot?
    @State private var resetMessage: String?
    @State private var resetFailed = false
    @State private var restoreTarget:String?
    @State private var section = "General"
    @State private var format = HostFormat.json
    @State private var spreadsheetSafe=false
    @State private var incoming:Workspace?
    @State private var preview = false
    @State private var replace = false
    @State private var notice:String?
    @State private var selectedFolder = "All hosts"
    private let sections: [(String, InterfaceGlyph)] = [("General",.settings),("Appearance",.paintbrush),("Terminal",.terminal),("SFTP",.folder),("Serial",.serial),("Security",.shield),("SSH Keys",.sshKey),("Vault",.lock),("Import & Export",.swap),("Keyboard Shortcuts",.keyboard),("Diagnostics",.bug),("About",.info)]
    var body:some View {
        VStack(spacing: 0) {
            Text("Settings")
                .font(.system(size: PortlaneDialogMetrics.titleSize, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, PortlanePopupDesign.padding)
                .frame(height: SettingsWindowLayout.headerHeight)
            PortlaneSurfaceDivider()
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: SettingsWindowLayout.navigationRowGap) {
                    ForEach(sections, id: \.0) { item in
                        Button { section = item.0 } label: {
                            HStack(spacing: WorkspaceToolbarLayout.labelGap) {
                                PortlaneIcon(glyph: item.1, color: .primary)
                                Text(item.0)
                                Spacer()
                            }
                            .padding(.horizontal, WorkspaceToolbarLayout.contentInset).frame(height: SettingsWindowLayout.navigationRowHeight)
                            .background(section == item.0 ? Color.primary.opacity(0.10) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 5))
                            .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                }
                .padding(SettingsWindowLayout.navigationInset).frame(width: 205).frame(maxHeight: .infinity, alignment: .topLeading)
                .background(Color.primary.opacity(0.035))
                PortlaneSurfaceDivider(vertical: true)
                ScrollView {
                    VStack(alignment: .leading, spacing: 15) {
                        if section != "About" { Text(section).font(.title2.weight(.semibold)) }
                        settingsContent
                    }.padding(PortlanePopupDesign.padding).frame(maxWidth: .infinity, alignment: .leading)
                }
            }.frame(maxHeight: .infinity)
            PortlaneSurfaceDivider()
            HStack {
                Spacer()
                Button("Done", action: close).portlanePrimaryAction(minWidth: PortlaneDialogMetrics.minimumActionWidth)
            }
            .padding(.horizontal, PortlanePopupDesign.padding)
            .frame(height: SettingsWindowLayout.footerHeight)
        }
        .frame(width: SettingsWindowLayout.contentSize.width, height: SettingsWindowLayout.contentSize.height)
        .buttonStyle(PortlaneButtonStyle(height: 34)).portlaneWindowSurface()
        .sheet(isPresented:Binding(get:{notice != nil},set:{if !$0{notice=nil}})){PortlaneNoticeDialog(title: "Portlane", message: notice ?? "", close: {notice=nil})}
        .sheet(isPresented:Binding(get:{restoreTarget != nil},set:{if !$0 {restoreTarget=nil}})){
            if let target=restoreTarget {
                PortlaneConfirmationDialog(title:"Restore Previous Backup?",message:"Replace saved \(target) with the previous local snapshot? The current file is preserved separately. Active sessions and vault credentials are not changed.",confirmTitle:"Restore",destructive:true,cancel:{restoreTarget=nil},confirm:{
                    restoreTarget=nil
                    do {try state.restorePrevious(scripts:target=="scripts");notice="Backup restored. Saved passwords are not included in backups."} catch {notice=error.localizedDescription}
                })
            }
        }
        .sheet(isPresented: $confirmingReset) {
            PortlaneConfirmationDialog(title:"Reset Configuration?", message:"Restore application preferences to their defaults? A private backup of the current preferences is saved first. Saved hosts, folders, scripts, vault credentials, vault settings, trusted keys and active connections are preserved. Customized preferences will be reset.", confirmTitle:"Reset Configuration", destructive:true, cancel:{confirmingReset=false}, confirm:{
                confirmingReset=false
                do {
                    let backup = try state.resetConfiguration()
                    resetFailed=false
                    resetMessage="Configuration reset. Previous preferences saved to \(backup.lastPathComponent) in the Data Folder."
                } catch {
                    resetFailed=true
                    resetMessage="Could Not Reset Configuration: \(error.localizedDescription)"
                }
            })
        }
        .sheet(isPresented: Binding(get: { configurationToRestore != nil }, set: { if !$0 { configurationToRestore = nil } })) {
            if let snapshot = configurationToRestore {
                PortlaneConfirmationDialog(title: "Restore Configuration?",
                    message: "Restore \(snapshot.count) saved preferences from \(snapshot.createdAt.formatted(date: .abbreviated, time: .shortened))? Preferences absent from the backup return to their defaults. Current preferences are backed up first. Saved hosts, scripts, credentials and vault settings remain unchanged." + (snapshot.enablesForwarding ? " Warning: This backup enables SSH forwarding for new connections." : "") + (snapshot.disablesPasteConfirmation ? " Multiline paste confirmation will be disabled." : ""),
                    confirmTitle: "Restore Configuration", destructive: true, cancel: { configurationToRestore = nil }, confirm: {
                        configurationToRestore = nil
                        do {
                            let backup = try state.restoreConfiguration(snapshot)
                            resetFailed = false
                            resetMessage = "Configuration restored. Previous preferences saved to \(backup.lastPathComponent) in the Data Folder."
                        } catch {
                            resetFailed = true
                            resetMessage = "Could Not Restore Configuration: \(error.localizedDescription)"
                        }
                    })
            }
        }
        .sheet(isPresented: $managingTrustedHosts) { TrustedHostsView() }
        .sheet(isPresented:$preview){if let data=incoming{VStack(alignment:.leading,spacing:PortlanePopupDesign.spacing){PortlanePopupHeader("Review Imported Hosts");Text("\(data.hosts.count) hosts · \(data.folders.count) folders").foregroundStyle(.secondary);List(data.hosts){h in HStack{VStack(alignment:.leading){Text(h.name);Text(h.fingerprint).font(.caption).foregroundStyle(.secondary)};Spacer();if state.workspace.hosts.contains(where:{$0.fingerprint==h.fingerprint}){Text("Duplicate").font(.caption).foregroundStyle(.secondary)}}};Toggle("Replace Existing Matching Connections",isOn:$replace).toggleStyle(PortlaneCheckboxStyle());Text("Duplicates match SSH endpoints or serial device and configuration. Otherwise existing hosts are kept. No passwords or private key contents are imported.").font(.caption).foregroundStyle(.secondary);PortlaneSurfaceDivider();PortlaneDialogActions(confirmTitle: "Import", cancel: {preview=false}, confirm: {state.persist(Transfer.merge(state.workspace,incoming:data,replace:replace));preview=false})}.padding(PortlanePopupDesign.padding).frame(width:520,height:420).buttonStyle(PortlaneButtonStyle(height:34)).portlaneSheetSurface()}}
    }
    @ViewBuilder var settingsContent: some View {
        switch section {
        case "General":
            Toggle("Show Sidebar", isOn: $sidebar).toggleStyle(PortlaneCheckboxStyle())
            FormRow("Workspace Sorting") {
                FormChoice(title: "Workspace Sorting", selection: $state.sortMode, options: ConfigurationReset.sortOptions.map { ($0, ConfigurationReset.sortTitle($0)) })
            }
            FormRow("Sidebar Width") { FormPointSlider(title: "Sidebar Width", value: $width, range: 175...420) }
            PortlaneSurfaceDivider()
            Text("Confirmations").font(.headline)
            Toggle("Confirm Before Quitting Portlane", isOn: $confirmQuit).toggleStyle(PortlaneCheckboxStyle())
            Toggle("Confirm Before Closing Connections", isOn: $confirmClose).toggleStyle(PortlaneCheckboxStyle())
            PortlaneSurfaceDivider()
            Text("Local Workspace").font(.headline)
            Text("Saved connections and scripts are stored in ~/Library/Application Support/Portlane. No account, AI service or cloud synchronization.").font(.callout).foregroundStyle(.secondary)
            Button("Open Data Folder") { NSWorkspace.shared.open(FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Portlane")) }
            PortlaneSurfaceDivider()
            Text("Configuration").font(.headline)
            Text("Reset preferences to their defaults or restore a previous configuration backup. Saved connections, scripts, credentials and vault settings are preserved.").font(.callout).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Button("Reset Configuration") { resetMessage=nil; confirmingReset=true }
                Button("Restore Configuration", action: chooseConfigurationBackup)
            }.disabled(!state.canResetConfiguration)
            if let resetMessage {
                Text(resetMessage).font(.caption).foregroundStyle(resetFailed ? Color.red : Color.secondary).textSelection(.enabled)
            }

            PortlaneSurfaceDivider()
            UpdatesSettingsView()

        case "Appearance":
            Text("Graphite & Mint").font(.headline)
            Text("Neutral graphite surfaces, muted sage folders and a restrained accent.").font(.callout).foregroundStyle(.secondary)
            FormRow("Interface Theme") { FormThemeSwitch(light: $light) }
            FormRow("Accent Color") { FormChoice(title: "Accent Color", selection: $accent, options: AppAppearance.accents.map { ($0.1, $0.0) }, swatch: { uiColor($0) }) }
        case "Terminal":
            TerminalPreferences()
        case "Serial":
            SerialPreferences()
        case "Diagnostics":
            DiagnosticsPreferences(state:state)
        case "SSH Keys":
            SSHKeyPreferences()
        case "Security":
            Text("SSH Security").font(.headline)
            Text("Host-key verification is required. Forwarding is disabled unless explicitly enabled for SSH terminal sessions. Only use SSH configurations you trust.").foregroundStyle(.secondary)
            Toggle("Allow SSH Agent Forwarding",isOn:$agentForwarding).toggleStyle(PortlaneCheckboxStyle())
            Toggle("Allow X11 Forwarding",isOn:$x11Forwarding).toggleStyle(PortlaneCheckboxStyle())
            Toggle("Allow Forwarding Configured In SSH Config",isOn:$configuredForwarding).toggleStyle(PortlaneCheckboxStyle())
            Toggle("Confirm Multiline Terminal Paste",isOn:$confirmMultilinePaste).toggleStyle(PortlaneCheckboxStyle())
            Text("Only enable forwarding for connections you trust. Tests and SFTP remain restricted.").font(.caption).foregroundStyle(.secondary)
            Button("Manage Trusted Hosts") { managingTrustedHosts = true }
            PortlaneSurfaceDivider()
            Text("Local Recovery").font(.headline)
            Text("Portlane keeps one previous validated snapshot of saved hosts and scripts. Backups do not include vault passwords.").foregroundStyle(.secondary)
            Button("Restore Workspace Backup"){restoreTarget="hosts"}.disabled(!state.hasWorkspaceBackup)
            Button("Restore Snippet Backup"){restoreTarget="scripts"}.disabled(!state.hasScriptBackup)
        case "Vault":
            VaultPreferences()
        case "SFTP":
            FormRow("Local Directory") {
                FormAccessoryField(title: "Local Directory", placeholder: "Default Local Directory", text: $localDirectory) {
                    FormBrowseButton(title: "Choose Local Directory", action: chooseLocalDirectory)
                }
            }
            FormRow("Download Limit") {FormChoice(title:"Download Limit Per Batch",selection:$sftpMaxDownloadGiB,options:[1,10,50,100,500,1024].map{($0,"\($0) GiB per batch")})}
            FormRow("Transfer Display") {
                FormTransferDisplaySwitch(selection: Binding(
                    get: { SFTPTransferDisplay(stored: storedTransferDisplay) },
                    set: { storedTransferDisplay = $0.rawValue }))
            }
            Text(SFTPTransferDisplay(stored: storedTransferDisplay).explanation).font(.caption).foregroundStyle(.secondary)
            Text("Transfers never overwrite an existing destination. Remote deletion is permanent and limited to files and empty folders.").font(.callout).foregroundStyle(.secondary)
        case "Import & Export":
            if format == .csv {
                Toggle("Spreadsheet-Safe CSV Export",isOn:$spreadsheetSafe).toggleStyle(PortlaneCheckboxStyle())
                Text("Spreadsheet-safe mode prefixes formula-like cells with an apostrophe. Use JSON for lossless backups; do not open untrusted raw CSV in a spreadsheet.").font(.caption).foregroundStyle(.secondary)
            }
            Text("Transfer or back up your saved connections.").foregroundStyle(.secondary)
            FormRow("Format") { FormChoice(title: "Format", selection: $format, options: HostFormat.allCases.map { ($0, $0.rawValue) }) }
            PortlaneSurfaceDivider()
            Text("Import Hosts").font(.headline)
            HStack { VStack(alignment: .leading, spacing: 4) { Text("Import From a File"); Text("Review hosts and duplicates before saving.").font(.caption).foregroundStyle(.secondary) }; Spacer(); Button("Choose File", action: importHosts) }
            if format == .ssh { Text("Imports literal Host entries and basic connection fields only. Include, Match, wildcard defaults and commands are not evaluated.").font(.caption).foregroundStyle(.secondary) }
            PortlaneSurfaceDivider()
            Text("Export Hosts").font(.headline)
            FormRow("Scope") { FormChoice(title: "Export Scope", selection: $selectedFolder, options: [("All hosts", "All Hosts")] + Array(Set(state.workspace.folders + state.workspace.hosts.map(\.folder).filter { !$0.isEmpty })).sorted().map { ($0, $0) }) }
            HStack { Text("\(exportWorkspace.hosts.count) connections").foregroundStyle(.secondary); Spacer(); Button("Export", action: exportHosts) }
            Text(format == .json ? "JSON preserves folders and SSH/serial profiles. Passwords and private key contents are excluded." : format == .ssh ? "OpenSSH exports SSH hosts only; serial profiles are omitted." : "CSV includes serial profiles. Empty folders and some metadata may be lost. No passwords or private key contents are exported.").font(.caption).foregroundStyle(.secondary)
        case "Keyboard Shortcuts":
            ShortcutSettingsView()
        case "About":
            PortlaneAboutCard()
        default:
            EmptyView()
        }
    }
    var exportWorkspace:Workspace { if selectedFolder == "All hosts" {return state.workspace};return Workspace(hosts:state.workspace.hosts.filter{$0.folder==selectedFolder || $0.folder.hasPrefix(selectedFolder+"/")},folders:state.workspace.folders.filter{$0==selectedFolder || $0.hasPrefix(selectedFolder+"/")}) }
    private func chooseConfigurationBackup() {
        let panel = NSOpenPanel()
        panel.title = "Choose Configuration Backup"
        panel.prompt = "Choose Backup"
        panel.directoryURL = state.configurationBackupDirectory
        panel.allowedContentTypes = [.propertyList]
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        resetMessage = nil
        do { configurationToRestore = try ConfigurationReset.read(url) }
        catch { resetFailed = true; resetMessage = "Could Not Open Configuration Backup: \(error.localizedDescription)" }
    }
    private func chooseLocalDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        if panel.runModal() == .OK, let url = panel.url { localDirectory = url.path }
    }
    func importHosts(){let p=NSOpenPanel();p.canChooseFiles=true;p.canChooseDirectories=false;p.allowsMultipleSelection=false;p.showsHiddenFiles=true;if p.runModal() == .OK,let url=p.url{do{let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0;guard size<10_000_000 else{throw HostError.invalid("Import file exceeds 10 MB.")};incoming=try Transfer.decode(Data(contentsOf:url),format:format);Diagnostics.shared.record(.importPassed);replace=false;preview=true}catch{Diagnostics.shared.record(.importFailed,.error);notice=error.localizedDescription}}}
    func exportHosts(){let p=NSSavePanel();p.nameFieldStringValue="portlane-hosts.\(format.ext)";if let type=UTType(filenameExtension:format.ext){p.allowedContentTypes=[type]};if p.runModal() == .OK,let url=p.url{do{try PrivateFile.write(Transfer.encode(exportWorkspace,format:format,spreadsheetSafe:spreadsheetSafe),to:url);Diagnostics.shared.record(.exportPassed)}catch{Diagnostics.shared.record(.exportFailed,.error);notice=error.localizedDescription}}}
}


/// The same restrained product layout as Mailane, on the Settings surface.
/// Third-party license notices remain in the packaged application resources.
private struct PortlaneAboutCard: View {
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unavailable"
    }
    private var icon: NSImage {
        Bundle.main.url(forResource: "Onyx", withExtension: "png")
            .flatMap { NSImage(contentsOf: $0) }
            ?? NSApplication.shared.applicationIconImage
            ?? NSImage(size: NSSize(width: 58, height: 58))
    }
    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 7) {
                Image(nsImage: icon)
                    .resizable().aspectRatio(contentMode: .fit)
                    .frame(width: 58, height: 58)
                    .accessibilityHidden(true)
                    .padding(.bottom, 4)
                Text("Portlane").font(.system(size: 24, weight: .semibold))
                Text("Version \(version)")
                    .foregroundStyle(.secondary)
                Text("A lightweight SSH, SFTP and serial client for macOS.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
            .padding(.bottom, 20)
            PortlaneSurfaceDivider()
            HStack(spacing: 12) {
                Text("Developer").foregroundStyle(.secondary)
                Spacer(minLength: 12)
                Text("Mohammad Naeim")
            }
            .padding(.vertical, 16)
            HStack(spacing: 12) {
                Text("Website").foregroundStyle(.secondary)
                Spacer(minLength: 12)
                Link("rootprompt.ir", destination: URL(string: "https://rootprompt.ir")!)
                    .buttonStyle(.plain)
                    .foregroundStyle(.primary)
                    .help("Open rootprompt.ir")
            }
            .padding(.vertical, 16)
            PortlaneSurfaceDivider()
            VStack(spacing: 12) {
                Text("No telemetry. Saved passwords are protected by the encrypted credential vault.")
                    .fixedSize(horizontal: false, vertical: true)
                Text("© 2026 RootPrompt")
            }
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 20)
        }
        .font(.system(size: 13))
        .padding(18)
        .frame(maxWidth: .infinity)
        // Inherit the window's background in both appearances. No separate
        // white/black card fill or outline; retain the internal dividers.
    }
}
