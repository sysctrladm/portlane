import AppKit
import Darwin
import SwiftUI
import PortlaneCore

/// Runs inside the separate askpass helper process, never on the workspace's
/// UI thread. It only returns the user's response to the existing protocol.
@MainActor enum AuthenticationDialog {
    static func request(prompt: String, hint: String, offerSave:Bool=false, saveChoice:(Bool)->Void={_ in}) -> String? {
        // A stopped SSH or SFTP process must not leave an orphaned modal.
        let watchParent = true
        let parent = getppid()
        if watchParent && parent <= 1 { return nil }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let defaults = UserDefaults.standard
        let light = defaults.bool(forKey: "lightTheme")
        let storedAccent = defaults.string(forKey: "accentColor") ?? "54DFBB"
        let accent = AppAppearance.accents.contains(where: { $0.1 == storedAccent }) ? storedAccent : "54DFBB"
        let icon = IconPreference.resolve(defaults.string(forKey: "dockIcon"))
        let image = Bundle.main.url(forResource: icon.resourceName, withExtension: "png")
            .flatMap { NSImage(contentsOf: $0) } ?? app.applicationIconImage ?? NSImage(size: NSSize(width: 48, height: 48))
        let kind = AuthenticationPrompt(prompt: prompt, hint: hint)
        var response: String?
        var remember=false
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 460, height: 300),
                            styleMask: [.titled], backing: .buffered, defer: false)
        panel.title = "Portlane — SSH"
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.appearance = NSAppearance(named: light ? .aqua : .darkAqua)
        let root = AuthenticationDialogView(prompt: prompt, kind: kind, light: light, accent: accent, icon: image, offerSave:offerSave, saveChoice:{remember=$0}) { value in
            response = value
            app.stopModal(withCode: value == nil ? .cancel : .OK)
        }
        let hosting = NSHostingView(rootView: root)
        panel.contentView = hosting
        panel.setContentSize(hosting.fittingSize)
        panel.center()
        app.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        let parentWatch: Timer? = watchParent ? Timer(timeInterval: 0.25, repeats: true) { _ in
            if getppid() != parent {
                MainActor.assumeIsolated { app.stopModal(withCode: .cancel) }
            }
        } : nil
        if let parentWatch { RunLoop.main.add(parentWatch, forMode: .modalPanel) }
        let result = app.runModal(for: panel)
        parentWatch?.invalidate()
        panel.orderOut(nil)
        panel.contentView = nil
        panel.close()
        if result == .OK {saveChoice(remember)}
        return result == .OK ? response : nil
    }
}

private struct AuthenticationDialogView: View {
    let prompt: String
    let kind: AuthenticationPrompt
    let light: Bool
    let accent: String
    let icon: NSImage
    let offerSave:Bool
    let saveChoice:(Bool)->Void
    let complete: (String?) -> Void
    @State private var remember=true
    @State private var response = ""
    @State private var revealed = false
    @State private var completed = false
    @State private var verified = false
    @FocusState private var fieldFocused: Bool

    private var verifiesServerKey: Bool {
        guard kind == .confirmation else { return false }
        let text = prompt.lowercased()
        return text.contains("continue connecting") || text.contains("fingerprint")
    }
    private var title: String {
        switch kind {
        case .confirmation: return verifiesServerKey ? "Verify SSH Server" : "SSH Confirmation"
        case .information: return "SSH Information"
        default: return "SSH Authentication"
        }
    }
    private var fieldLabel: String {
        switch kind {
        case .confirmation: return "Response"
        case .password: return "Password"
        case .passphrase: return "Passphrase"
        default: return "Authentication response"
        }
    }
    private var submitTitle: String {
        switch kind {
        case .information: return "OK"
        case .password: return "Connect"
        default: return "Continue"
        }
    }
    private var canSubmit: Bool { AuthenticationPrompt.validResponse(response) }
    private var foregroundAccent: Color { uiColor(light && accent == "54DFBB" ? "18765E" : accent) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            promptText
            if verifiesServerKey {
                Text("Verify the fingerprint with a trusted source before accepting the server key.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if verifiesServerKey {
                Toggle("I Have Verified the New Fingerprint",isOn:$verified).toggleStyle(PortlaneCheckboxStyle())
                Text("This connection uses OpenSSH’s configured trust policy. Accept Once is unavailable for this configuration.").font(.caption).foregroundStyle(.secondary)
                HStack(spacing:10) {
                    Button("Reject") { finish(nil) }.keyboardShortcut(.cancelAction)
                    Spacer()
                    Button("Accept Once") {}.disabled(true)
                    Button("Accept") { finish("yes") }.buttonStyle(PortlaneButtonStyle(height:FormMetrics.height,minWidth:112,accent:uiColor(accent))).disabled(!verified)
                }.buttonStyle(PortlaneButtonStyle(height:FormMetrics.height,minWidth:112))
            } else {
                if kind != .information { inputSection }
                if offerSave {Toggle("Save or Update Password After Successful Authentication",isOn:$remember).toggleStyle(PortlaneCheckboxStyle());Text("A rejected password will not replace the saved password.").font(.caption).foregroundStyle(.secondary)}
                actions
            }
        }
        .padding(22).frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(nsColor: .windowBackgroundColor))
        .preferredColorScheme(light ? .light : .dark)
        .onAppear {
            if kind != .information && !verifiesServerKey { DispatchQueue.main.async { fieldFocused = true } }
        }
        .onExitCommand { finish(kind == .information ? "" : nil) }
    }
    private var header: some View {
        HStack(spacing: 12) {
            Image(nsImage: icon).resizable().interpolation(.high).frame(width: 48, height: 48)
                .accessibilityHidden(true)
            Text(title).font(.title2.weight(.semibold))
        }
    }
    @ViewBuilder private var promptText: some View {
        if prompt.count > 360 || prompt.filter({ $0 == "\n" }).count > 5 {
            ScrollView {
                Text(prompt).frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }.frame(height: 144)
        } else {
            Text(prompt).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
    }
    private var inputSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(fieldLabel).font(.system(size: 13, weight: .medium))
            HStack(spacing: 8) {
                inputField
                if kind.isSecret {
                    Button {
                        revealed.toggle()
                        DispatchQueue.main.async { fieldFocused = true }
                    } label: {
                        Image(systemName: revealed ? "eye.slash" : "eye")
                            .font(.system(size: 13)).foregroundStyle(.secondary)
                            .frame(width: 24, height: 26)
                    }.buttonStyle(.plain)
                        .help(revealed ? "Hide response" : "Show response")
                        .accessibilityLabel(revealed ? "Hide response" : "Show response")
                }
            }
            .portlaneField()
            .overlay(RoundedRectangle(cornerRadius: FormMetrics.radius)
                .strokeBorder(foregroundAccent.opacity(fieldFocused ? 1 : 0), lineWidth: 1))
            if !canSubmit {
                Text("The response must be a single line.").font(.caption).foregroundStyle(.red)
            }
        }
    }
    @ViewBuilder private var inputField: some View {
        if kind.isSecret && !revealed {
            SecureField(fieldLabel, text: $response)
                .focused($fieldFocused).onSubmit(submit)
        } else {
            TextField(kind == .confirmation ? "Type the Requested Response" : fieldLabel, text: $response)
                .focused($fieldFocused).onSubmit(submit)
        }
    }
    private var actions: some View {
        HStack(spacing: 10) {
            Spacer()
            if kind != .information {
                Button("Cancel") { finish(nil) }
                    .buttonStyle(PortlaneButtonStyle(height: FormMetrics.height, minWidth: 112))
                    .keyboardShortcut(.cancelAction)
            }
            Button(submitTitle, action: submit)
                .buttonStyle(PortlaneButtonStyle(height: FormMetrics.height, minWidth: 112, accent: uiColor(accent)))
                .keyboardShortcut(.defaultAction)
                .disabled(!canSubmit)
        }
    }
    private func submit() {
        guard canSubmit else { return }
        finish(kind == .information ? "" : response)
    }
    private func finish(_ value: String?) {
        guard !completed else { return }
        completed = true
        saveChoice(offerSave && remember)
        response = ""
        complete(value)
    }
}
