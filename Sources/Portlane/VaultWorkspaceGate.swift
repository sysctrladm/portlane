import AppKit
import SwiftUI
import PortlaneCore

@MainActor struct VaultWorkspaceGate: View {
    @ObservedObject var state: AppState
    @ObservedObject private var updates = SoftwareUpdates.shared
    @ObservedObject private var vault = LocalVault.shared
    @AppStorage(InterfaceThemePreference.key) private var light = InterfaceThemePreference.defaultLight
    @Environment(\.pixelLength) private var pixelLength
    var body: some View {
        Group {
            if vault.unlocked { WorkspaceView(state: state) }
            else { VaultAccessPage(vault: vault) }
        }.frame(minWidth: WorkspaceWindowLayout.minimumContentSize.width, minHeight: WorkspaceWindowLayout.minimumContentSize.height)
        .background(InterfacePalette(light: light).gray(InterfacePalette(light: light).panel), ignoresSafeAreaEdges: .top)
        .overlay(alignment: .top) {
            // Draw at the content boundary, independently of native titlebar styling.
            InterfacePalette(light: light).gray(InterfacePalette(light: light).border)
                .frame(height: pixelLength)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .overlay(alignment: .bottomTrailing) { if vault.unlocked { UpdateNoticeView() } }
        .sheet(isPresented: $updates.details) { UpdateDetailsView() }
        .preferredColorScheme(light ? .light : .dark)
    }
}

@MainActor private struct VaultAccessPage: View {
    @ObservedObject var vault: LocalVault
    @AppStorage(InterfaceThemePreference.key) private var light = InterfaceThemePreference.defaultLight
    @AppStorage("accentColor") private var accent = "54DFBB"
    @State private var password = ""
    @State private var confirmation = ""
    @State private var showPassword = false
    @State private var showConfirmation = false
    @State private var busy = false
    @State private var problem: String?
    @FocusState private var focus: Int?
    private var creating: Bool { !vault.created }
    private var c: Chrome { Chrome(light: light, accent: AppAppearance.accents.contains { $0.1 == accent } ? accent : "54DFBB") }
    private var canSubmit: Bool { !busy && !password.isEmpty && (!creating || !confirmation.isEmpty) }
    var body: some View {
        VStack(spacing: VaultAccessCardMetrics.spacing) {
            VStack(spacing: VaultAccessCardMetrics.headerSpacing) {
                PortlaneIconArtwork(glyph: .lock, color: c.text, size: VaultAccessCardMetrics.iconSize)
                Text(creating ? "Create Credential Vault" : "Unlock Credential Vault").font(.system(size: PortlaneDialogMetrics.titleSize, weight: .semibold))
                Text(creating ? "Create a master password to secure your credentials and protect access to Portlane." : "Enter your master password to unlock Portlane.").font(.system(size: PortlaneDialogMetrics.bodySize)).foregroundStyle(c.muted).multilineTextAlignment(.center)
            }
            VStack(alignment: .leading, spacing: 12) {
                passwordField("Master Password", value: $password, revealed: $showPassword, index: 0, biometric: !creating && vault.biometricEnabled && vault.touchIDAvailable)
                if creating { passwordField("Confirm Password", value: $confirmation, revealed: $showConfirmation, index: 1) }
            }
            if let problem { Text(problem).font(.system(size: 12)).foregroundStyle(c.red).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading) }
            Button(action: submit) {
                Text(busy ? "Working…" : creating ? "Create Vault" : "Unlock").frame(maxWidth: .infinity)
            }.portlanePrimaryAction().disabled(!canSubmit).keyboardShortcut(.defaultAction)
            Text(creating ? "Use at least 12 characters. Keep your master password safe." : "Encrypted credentials. Keep your password safe.").font(.system(size: 12)).foregroundStyle(c.muted).multilineTextAlignment(.center)
        }.padding(VaultAccessCardMetrics.padding).frame(width: VaultAccessCardMetrics.width).background(c.terminal, in: RoundedRectangle(cornerRadius: VaultAccessCardMetrics.radius)).overlay(RoundedRectangle(cornerRadius: VaultAccessCardMetrics.radius).strokeBorder(c.border, lineWidth: 1)).foregroundStyle(c.text)
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(c.panel, ignoresSafeAreaEdges: [])
        .onAppear { focus = 0 }
        .onDisappear { password="";confirmation="";showPassword=false;showConfirmation=false }
    }
    private func passwordField(_ title: String, value: Binding<String>, revealed: Binding<Bool>, index: Int, biometric: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: VaultAccessCardMetrics.labelGap) {
            Text(title).font(.system(size: VaultAccessCardMetrics.labelSize)).foregroundStyle(c.muted)
            HStack(spacing: VaultFieldAccessoryLayout.accessoryGap) {
                Group {
                    if revealed.wrappedValue { TextField("", text: value) }
                    else { SecureField("", text: value) }
                }.textFieldStyle(.plain).font(.system(size: 13)).focused($focus, equals: index).accessibilityLabel(title).onSubmit { if creating && index == 0 {focus=1} else {submit()} }
                // Match the adjacent Touch ID accessory: no toolbar hover fill.
                Button(action: { revealed.wrappedValue.toggle(); focus = index }) {
                    PortlaneIcon(glyph: .eye, color: revealed.wrappedValue ? c.green : c.muted)
                        .portlaneIconControlFrame().contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .help(revealed.wrappedValue ? "Hide Password" : "Show Password")
                    .accessibilityLabel(revealed.wrappedValue ? "Hide Password" : "Show Password")
                if biometric {
                    Rectangle().fill(c.border).frame(width: 1, height: VaultFieldAccessoryLayout.separatorHeight)
                    Button(action: touchID) { Image(systemName: "touchid").resizable().scaledToFit().frame(width: InterfaceGlyph.actionCanvas, height: InterfaceGlyph.actionCanvas).foregroundStyle(c.muted).portlaneIconControlFrame().contentShape(Rectangle()) }.buttonStyle(.plain).help("Unlock With Touch ID").accessibilityLabel("Unlock With Touch ID")
                }
            }.portlaneAccessoryField(focusColor: focus == index ? c.green : nil).disabled(busy)
        }
    }
    private func submit() {
        guard canSubmit else {return}
        if creating, let error = VaultPasswordPolicy.confirmationError(password, confirmation) {problem=error;return}
        do {
            let work = try creating ? vault.prepareCreate(password: password) : vault.prepareUnlock(password: password)
            busy=true;problem=nil;showPassword=false;showConfirmation=false;password="";confirmation="";focus=nil
            DispatchQueue.global(qos: .userInitiated).async {
                let result = Result {try work()}
                DispatchQueue.main.async {
                    defer {busy=false}
                    do {try result.get()()} catch {Diagnostics.shared.record(creating ? .vaultCreateFailed : .vaultUnlockFailed,.warning);problem=error.localizedDescription;focus=0}
                }
            }
        } catch {Diagnostics.shared.record(creating ? .vaultCreateFailed : .vaultUnlockFailed,.warning);problem=error.localizedDescription}
    }
    private func touchID() {
        guard !busy,!creating else {return}
        busy=true;problem=nil;showPassword=false
        defer {busy=false}
        do {try vault.unlockBiometric()} catch {Diagnostics.shared.record(.vaultTouchIDFailed,.warning);problem="Touch ID did not unlock the vault. Use your Master Password or try again.";focus=0}
    }
}
