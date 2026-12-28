import AppKit
import Darwin
import SwiftUI
import PortlaneCore

/// Presented in the workspace process, attached to its owning window.
@MainActor enum AuthenticationDialog {
    static func present(_ request: WorkspacePromptRequest, on parent:NSWindow, complete:@escaping (WorkspacePromptReply)->Void) {
        let defaults=UserDefaults.standard
        let light=InterfaceThemePreference.isLight(defaults:defaults)
        let accent=defaults.string(forKey:"accentColor") ?? "54DFBB"
        let kind=AuthenticationPrompt(prompt:request.prompt,hint:request.hint)
        let panel=PortlanePopupPanel(contentRect:NSRect(x:0,y:0,width:460,height:300),styleMask:[.borderless],backing:.buffered,defer:false)
        panel.configurePopup(title:"SSH Authentication",light:light)
        var remember=false
        var reply=WorkspacePromptReply()
        let root=AuthenticationDialogView(prompt:request.prompt,kind:kind,light:light,accent:accent,offerSave:request.offerSave,saveChoice:{remember=$0}) { value in
            reply=WorkspacePromptReply(response:value,remember:remember)
            parent.endSheet(panel,returnCode:value == nil ? .cancel : .OK)
        }
        let hosting=NSHostingView(rootView:root)
        panel.installPopupSurface(hosting,light:light);panel.setContentSize(hosting.fittingSize)
        WorkspacePromptBridge.present(panel,on:parent,request:request) { accepted in complete(accepted ? reply : .init()) }
    }
}

private struct AuthenticationDialogView: View {
    let prompt: String
    let kind: AuthenticationPrompt
    let light: Bool
    let accent: String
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
        VStack(alignment: .leading, spacing: PortlanePopupDesign.spacing) {
            PortlanePopupHeader(title)
            promptText
            if verifiesServerKey {
                Text("Verify the fingerprint with a trusted source before accepting the server key.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if verifiesServerKey {
                Toggle("I Have Verified the New Fingerprint",isOn:$verified).toggleStyle(PortlaneCheckboxStyle())
                Text("This connection uses OpenSSH’s configured trust policy. Accept Once is unavailable for this configuration.").font(.caption).foregroundStyle(.secondary)
                PortlaneSurfaceDivider()
                PortlaneDialogActions(confirmTitle: "Accept", cancelTitle: "Reject", enabled: verified, defaultAction: false, cancelIsDefault: true, alternateTitle: "Accept Once", alternateEnabled: false, cancel: { finish(nil) }, confirm: { if verified { finish("yes") } })
            } else {
                if kind != .information { inputSection }
                if offerSave {Toggle("Save or Update Password After Successful Authentication",isOn:$remember).toggleStyle(PortlaneCheckboxStyle());Text("A rejected password will not replace the saved password.").font(.caption).foregroundStyle(.secondary)}
                PortlaneSurfaceDivider()
                actions
            }
        }
        .padding(PortlanePopupDesign.padding).frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .portlaneWindowSurface()
        .onAppear {
            if kind != .information && !verifiesServerKey { DispatchQueue.main.async { fieldFocused = true } }
        }
        .onExitCommand { finish(kind == .information ? "" : nil) }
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
                        PortlaneIcon(glyph: revealed ? .eyeOff : .eye, color: .secondary)
                            .portlaneIconControlFrame().contentShape(Rectangle())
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
            SecureField(fieldLabel, text: $response.singleLine()).lineLimit(1)
                .focused($fieldFocused).onSubmit(submit)
        } else {
            TextField(kind == .confirmation ? "Type the Requested Response" : fieldLabel, text: $response.singleLine()).lineLimit(1)
                .focused($fieldFocused).onSubmit(submit)
        }
    }
    private var actions: some View {
        PortlaneDialogActions(confirmTitle: submitTitle, cancelTitle: kind == .information ? nil : "Cancel", enabled: canSubmit, cancel: { finish(nil) }, confirm: submit)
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
