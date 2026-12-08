import SwiftUI
import AppKit
import PortlaneCore

extension ShortcutBinding {
    var keyboardShortcut: KeyboardShortcut? {
        guard !isUnassigned, validationError == nil else { return nil }
        let character: Character
        if let n = functionNumber, let scalar = UnicodeScalar(0xF704 + n - 1) {
            character = Character(String(scalar))
        } else if let first = key.first { character = first }
        else { return nil }
        var modifiers: EventModifiers = []
        if command { modifiers.insert(.command) }
        if shift { modifiers.insert(.shift) }
        if option { modifiers.insert(.option) }
        if control { modifiers.insert(.control) }
        return KeyboardShortcut(KeyEquivalent(character), modifiers: modifiers)
    }
}

struct ShortcutSettingsView: View {
    @AppStorage(ShortcutPreferences.storageKey) private var stored = "{}"
    @AppStorage("accentColor") private var accent = "54DFBB"
    @State private var editor: EditRequest?
    @State private var restoringAll = false
    private var preferences: ShortcutPreferences { .init(stored: stored) }
    private struct EditRequest: Identifiable {
        let action: ShortcutAction
        let restore: Bool
        var id: String { action.rawValue + (restore ? ":restore" : ":edit") }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Click a shortcut to record a new key combination.")
                .font(.callout).foregroundStyle(.secondary)
            ForEach(ShortcutAction.allCases) { action in
                shortcutRow(action)
                Divider()
            }
            HStack {
                Text("\(preferences.customizedCount) Customized Shortcuts")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Restore All Defaults") { restoringAll = true }
                    .buttonStyle(PortlaneButtonStyle(height: FormMetrics.height))
                    .disabled(preferences.customizedCount == 0)
            }.padding(.top, 4)
        }
        .sheet(item: $editor) { request in
            ShortcutEditor(action: request.action, restore: request.restore, stored: $stored).portlaneWindowSurface()
        }
        .sheet(isPresented: $restoringAll) {
            PortlaneConfirmationDialog(title: "Restore All Defaults?", message: "All customized keyboard shortcuts will be replaced with their original assignments.", confirmTitle: "Restore", cancel: { restoringAll = false }, confirm: {
                var next = preferences; next.restoreAll(); stored = next.stored; restoringAll = false
            })
        }
    }
    private func shortcutRow(_ action: ShortcutAction) -> some View {
        let binding = preferences.binding(for: action)
        let customized = preferences.isCustomized(action)
        return HStack(spacing: 8) {
            Text(action.title).font(.system(size: 13))
            Spacer(minLength: 8)
            Button { editor = .init(action: action, restore: false) } label: {
                Text(binding.display).font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(customized ? uiColor(accent) : Color.primary)
                    .frame(minWidth: 104)
            }
            .buttonStyle(PortlaneButtonStyle(height: FormMetrics.height))
            .help("Change \(action.title)")
            .accessibilityLabel("\(action.title): \(binding.display)")
            Button {
                var next = preferences
                if next.restore(action) { stored = next.stored }
                else { editor = .init(action: action, restore: true) }
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 13, weight: .medium)).frame(width: 14)
            }
            .buttonStyle(PortlaneButtonStyle(height: FormMetrics.height))
            .disabled(!customized)
            .help("Restore Default: \(action.defaultBinding.display)")
            .accessibilityLabel("Restore Default for \(action.title)")
        }
    }
}

private struct ShortcutEditor: View {
    let action: ShortcutAction
    let restore: Bool
    @Binding var stored: String
    @Environment(\.dismiss) private var dismiss
    @AppStorage("accentColor") private var accent = "54DFBB"
    @State private var draft: ShortcutBinding
    @State private var recordingError: String?
    init(action: ShortcutAction, restore: Bool, stored: Binding<String>) {
        self.action = action; self.restore = restore; self._stored = stored
        let current = ShortcutPreferences(stored: stored.wrappedValue)
        _draft = State(initialValue: restore ? action.defaultBinding : current.binding(for: action))
    }
    private var preferences: ShortcutPreferences { .init(stored: stored) }
    private var conflict: ShortcutAction? { preferences.conflict(for: draft, excluding: action) }
    private var invalid: String? { recordingError ?? draft.validationError }
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(restore ? "Restore Default?" : "Change Shortcut").font(.title2.weight(.semibold))
            Text(action.title).foregroundStyle(.secondary)
            Text(draft.display).font(.system(size: 22, weight: .medium, design: .monospaced))
                .foregroundStyle(uiColor(accent)).frame(maxWidth: .infinity).frame(height: 70)
                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: FormMetrics.radius))
                .overlay(RoundedRectangle(cornerRadius: FormMetrics.radius).strokeBorder(uiColor(accent), lineWidth: 1))
                .accessibilityLabel("Recorded Shortcut: \(draft.display)")
            if !restore {
                Text("Press Your Desired Key Combination").font(.callout)
                Text("Include Command. Shift, Option and Control are optional. Terminal control keys and standard macOS shortcuts are protected.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button("Unassign Shortcut") { draft = .unassigned; recordingError = nil }
                    .buttonStyle(PortlaneButtonStyle(height: FormMetrics.height))
                    .disabled(draft.isUnassigned && recordingError == nil)
            }
            if let invalid {
                Text(invalid).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            } else if let conflict {
                Text("\(draft.display) is already assigned to \(conflict.title). Reassigning it will leave that action unassigned.")
                    .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            PortlaneDialogActions(confirmTitle: conflict == nil ? (restore ? "Restore" : "Save") : "Reassign", enabled: invalid == nil,
                                  defaultAction: false, cancel: { dismiss() }, confirm: save)
        }
        .padding(22).frame(width: 450)
        .background {
            if !restore {
                ShortcutCaptureView(onRecord: { value in
                    draft = value; recordingError = value.validationError
                }, onCancel: { dismiss() })
            }
        }
        .onExitCommand { dismiss() }
    }
    private func save() {
        var next = preferences
        guard invalid == nil, next.assign(draft, to: action, reassign: conflict != nil) else { return }
        stored = next.stored; dismiss()
    }
}

/// The local monitor is installed only while the recording sheet has a window.
/// It intercepts key equivalents before the menu can execute them, and is removed
/// when the sheet disappears. No global event taps or accessibility permission.
private struct ShortcutCaptureView: NSViewRepresentable {
    var onRecord: (ShortcutBinding) -> Void
    var onCancel: () -> Void
    func makeNSView(context: Context) -> CaptureSurface { CaptureSurface() }
    func updateNSView(_ view: CaptureSurface, context: Context) {
        view.onRecord = onRecord; view.onCancel = onCancel
    }
    static func dismantleNSView(_ view: CaptureSurface, coordinator: ()) {
        view.removeMonitor(); view.onRecord = nil; view.onCancel = nil
    }
    final class CaptureSurface: NSView {
        var onRecord: ((ShortcutBinding) -> Void)?
        var onCancel: (() -> Void)?
        private var monitor: Any?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow(); removeMonitor()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let window = self.window,
                      NSApp.keyWindow === window,
                      event.window == nil || event.window === window else { return event }
                let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                let command = flags.contains(.command)
                let shift = flags.contains(.shift)
                let option = flags.contains(.option)
                let control = flags.contains(.control)
                if !command && !shift && !option && !control && event.keyCode == 53 { self.onCancel?(); return nil }
                // Allow Tab/Shift-Tab and Return to navigate/activate sheet controls.
                if !command && !option && !control && [36, 48, 76].contains(event.keyCode) { return event }
                if !event.isARepeat {
                    let value = ShortcutBinding.recorded(characters: event.charactersIgnoringModifiers ?? "", command: command, shift: shift, option: option, control: control)
                    self.onRecord?(value)
                }
                return nil
            }
        }
        func removeMonitor() {
            if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
        }
        deinit { if let monitor { NSEvent.removeMonitor(monitor) } }
    }
}
