import AppKit
import SwiftUI
import PortlaneCore

/// Synchronous main-process dialogs for operations that must pause until a
/// decision is made (terminal paste, vault access). Keep the existing helper
/// process dialogs separate. No native alert buttons or default blue styling.
@MainActor enum PortlaneModal {
    private static var active = false
    static func run<Content: View>(content: (@escaping (Bool) -> Void) -> Content) -> Bool {
        precondition(Thread.isMainThread)
        guard !active else { return false }
        active = true
        defer { active = false }
        let app = NSApplication.shared
        let light = UserDefaults.standard.bool(forKey: "lightTheme")
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 460, height: 300),
                            styleMask: [.titled], backing: .buffered, defer: false)
        panel.title = "Portlane"
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.appearance = NSAppearance(named: light ? .aqua : .darkAqua)
        let root = content { accepted in app.stopModal(withCode: accepted ? .OK : .cancel) }
            .preferredColorScheme(light ? .light : .dark)
        let hosting = NSHostingView(rootView: root)
        panel.contentView = hosting
        panel.setContentSize(hosting.fittingSize)
        panel.center()
        panel.makeKeyAndOrderFront(nil)
        let result = app.runModal(for: panel)
        panel.orderOut(nil)
        panel.contentView = nil
        panel.close()
        return result == .OK
    }
    static func confirm(title: String, message: String, action: String, destructive: Bool = false) -> Bool {
        run { finish in
            PortlaneConfirmationDialog(title: title, message: message, confirmTitle: action,
                destructive: destructive, cancel: { finish(false) }, confirm: { finish(true) })
                .onExitCommand { finish(false) }
        }
    }
    static func notice(title: String, message: String) {
        // A background authentication callback can arrive while another modal
        // is open. Defer its notice until the current modal exits.
        if active {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { notice(title: title, message: message) }
            return
        }
        _ = run { finish in PortlaneNoticeDialog(title: title, message: message, close: { finish(true) }) }
    }
    static func passwords(title: String, detail: String, fields: [String], action: String,
                          destructive: Bool = false, submit: @escaping ([String]) throws -> Void) -> Bool {
        run { finish in
            VaultPasswordDialog(title: title, detail: detail, fields: fields, action: action,
                destructive: destructive, submit: submit, finish: finish)
        }
    }
}

private struct VaultPasswordDialog: View {
    let title: String
    let detail: String
    let fields: [String]
    let action: String
    let destructive: Bool
    let submit: ([String]) throws -> Void
    let finish: (Bool) -> Void
    @State private var values: [String]
    @State private var error: String?
    @State private var submitting = false
    @FocusState private var focused: Int?

    init(title: String, detail: String, fields: [String], action: String, destructive: Bool,
         submit: @escaping ([String]) throws -> Void, finish: @escaping (Bool) -> Void) {
        self.title = title; self.detail = detail; self.fields = fields; self.action = action
        self.destructive = destructive; self.submit = submit; self.finish = finish
        _values = State(initialValue: Array(repeating: "", count: fields.count))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                if let url = Bundle.main.url(forResource: "Onyx", withExtension: "png"), let image = NSImage(contentsOf: url) {
                    Image(nsImage: image).resizable().frame(width: 48, height: 48).accessibilityHidden(true)
                }
                Text(title).font(.title2.weight(.semibold))
            }
            Text(detail).fixedSize(horizontal: false, vertical: true)
            ForEach(fields.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 5) {
                    Text(fields[i]).font(.system(size: 13, weight: .medium))
                    SecureField(fields[i], text: $values[i]).portlaneField()
                        .focused($focused, equals: i).accessibilityLabel(fields[i])
                        .onSubmit {
                            if i + 1 < fields.count { focused = i + 1 }
                            else if !destructive { attempt() }
                        }
                }
            }
            // Reserve room so a modal never closes or hides its actions when
            // validation fails; longer errors can scroll inside this region.
            ScrollView {
                if let error {
                    Text(error).font(.caption).foregroundStyle(Color.red)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityLabel("Error: \(error)")
                }
            }.frame(height: 44)
            Divider()
            PortlaneDialogActions(confirmTitle: action, destructive: destructive,
                enabled: !submitting && (!destructive || values.allSatisfy { !$0.isEmpty }), defaultAction: false,
                cancel: { if !submitting { close(false) } }, confirm: attempt)
        }.padding(22).frame(width: 460).fixedSize(horizontal: false, vertical: true)
            .onAppear { focused = 0 }
            .onExitCommand { if !submitting { close(false) } }
            .onChange(of: values) { _, _ in error = nil }
            .onDisappear { values = Array(repeating: "", count: fields.count) }
    }
    private func attempt() {
        guard !submitting else { return }
        submitting = true
        defer { submitting = false }
        do { try submit(values); close(true) }
        catch { self.error = error.localizedDescription }
    }
    private func close(_ accepted: Bool) {
        values = Array(repeating: "", count: fields.count)
        finish(accepted)
    }
}
