import AppKit
import PortlaneCore

/// Main-process synchronous decisions use AppKit target/action, not a SwiftUI
/// hosting tree inside a nested modal event loop. This also avoids holding a
/// SwiftUI update transaction open while a password prompt is visible.
@MainActor enum PortlaneModal {
    private static var active = false
    private static func run(title: String, detail: String, fields: [String], action: String,
                            destructive: Bool, cancel: Bool, submit: @escaping ([String]) throws -> Void) -> Bool {
        precondition(Thread.isMainThread)
        guard !active else { return false }
        active = true
        defer { active = false }
        let dialog = NativePortlaneDialog(title: title, detail: detail, fields: fields, action: action,
                                         destructive: destructive, hasCancel: cancel, submit: submit)
        return dialog.run()
    }
    static func confirm(title: String, message: String, action: String, destructive: Bool = false) -> Bool {
        run(title: title, detail: message, fields: [], action: action, destructive: destructive, cancel: true) { _ in }
    }
    static func notice(title: String, message: String) {
        if active {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { notice(title: title, message: message) }
            return
        }
        _ = run(title: title, detail: message, fields: [], action: "OK", destructive: false, cancel: false) { _ in }
    }
    static func passwords(title: String, detail: String, fields: [String], action: String,
                          destructive: Bool = false, submit: @escaping ([String]) throws -> Void) -> Bool {
        run(title: title, detail: detail, fields: fields, action: action,
            destructive: destructive, cancel: true, submit: submit)
    }
}

private final class DialogSurface: NSView {
    override var isFlipped: Bool { true }
}

@MainActor private final class NativePortlaneDialog: NSObject, NSTextFieldDelegate {
    private let panel: NSPanel
    private let surface = DialogSurface()
    private let heading: NSTextField
    private let detail: NSTextField
    private let icon = NSImageView()
    private let errorLabel = NSTextField(wrappingLabelWithString: "")
    private let divider = NSBox()
    private var labels: [NSTextField] = []
    private var inputs: [NSSecureTextField] = []
    private var inputSurfaces: [DialogSurface] = []
    private var focusColor = NSColor.controlAccentColor
    private var fieldBorder: NSColor { (light ? NSColor.black : NSColor.white).withAlphaComponent(0.18) }
    private let confirm: NSButton
    private let cancel: NSButton?
    private let destructive: Bool
    private let submit: ([String]) throws -> Void
    private let light: Bool
    private var busy = false
    private var finished = false
    private var errorMessage = ""
    private let width: CGFloat = 460
    private let padding: CGFloat = 22

    init(title: String, detail: String, fields: [String], action: String, destructive: Bool,
         hasCancel: Bool, submit: @escaping ([String]) throws -> Void) {
        self.destructive = destructive; self.submit = submit
        light = UserDefaults.standard.bool(forKey: "lightTheme")
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 460, height: 240),
                        styleMask: [.titled], backing: .buffered, defer: false)
        heading = NSTextField(wrappingLabelWithString: title)
        self.detail = NSTextField(wrappingLabelWithString: detail)
        confirm = NSButton(title: action, target: nil, action: nil)
        cancel = hasCancel ? NSButton(title: "Cancel", target: nil, action: nil) : nil
        super.init()
        panel.title = "Portlane"
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.worksWhenModal = true
        panel.appearance = NSAppearance(named: light ? .aqua : .darkAqua)
        panel.contentView = surface
        panel.autorecalculatesKeyViewLoop = false
        heading.font = .systemFont(ofSize: 20, weight: .semibold)
        self.detail.font = .systemFont(ofSize: 13)
        if let url = Bundle.main.url(forResource: "Onyx", withExtension: "png") { icon.image = NSImage(contentsOf: url) }
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.setAccessibilityElement(false)
        errorLabel.font = .systemFont(ofSize: 12)
        errorLabel.textColor = light ? nativeColor("B42332") : nativeColor("E06C75")
        errorLabel.isHidden = true
        divider.boxType = .separator
        [icon, heading, self.detail, errorLabel, divider].forEach { surface.addSubview($0) }
        let requested = UserDefaults.standard.string(forKey: "accentColor") ?? "54DFBB"
        let accent = AppAppearance.accents.contains { $0.1 == requested } ? requested : "54DFBB"
        focusColor = nativeColor(light && accent == "54DFBB" ? "18765E" : accent)
        for name in fields {
            let label = NSTextField(labelWithString: name)
            label.font = .systemFont(ofSize: 13, weight: .medium)
            let input = NSSecureTextField()
            input.font = .systemFont(ofSize: 13)
            input.placeholderString = name
            input.setAccessibilityLabel(name)
            input.target = self; input.action = #selector(fieldReturn(_:))
            input.isEditable = true; input.isSelectable = true
            input.isBezeled = false; input.isBordered = false; input.drawsBackground = false
            input.focusRingType = .none; input.cell?.focusRingType = .none
            input.delegate = self
            let fieldSurface = DialogSurface()
            fieldSurface.wantsLayer = true
            fieldSurface.layer?.cornerRadius = FormMetrics.radius
            fieldSurface.layer?.backgroundColor = (light ? NSColor.white : NSColor.white.withAlphaComponent(0.055)).cgColor
            fieldSurface.layer?.borderWidth = 1
            fieldSurface.layer?.borderColor = fieldBorder.cgColor
            labels.append(label); inputs.append(input); inputSurfaces.append(fieldSurface)
            surface.addSubview(label); surface.addSubview(fieldSurface); fieldSurface.addSubview(input)
        }
        configure(confirm, fill: nativeColor(destructive ? "E06C75" : accent), foreground: NSColor.black.withAlphaComponent(0.88), selector: #selector(accept(_:)))
        if let cancel {
            configure(cancel, fill: (light ? NSColor.black : NSColor.white).withAlphaComponent(0.065), foreground: light ? .black : .white, selector: #selector(reject(_:)))
            cancel.keyEquivalent = "\u{1b}"
        } else { confirm.keyEquivalent = "\u{1b}" }
        if !destructive && inputs.isEmpty { confirm.keyEquivalent = "\r" }
        let keyViews: [NSView] = inputs.map { $0 as NSView } + (cancel.map { [$0 as NSView] } ?? []) + [confirm]
        for i in keyViews.indices { keyViews[i].nextKeyView = keyViews[(i + 1) % keyViews.count] }
        panel.initialFirstResponder = inputs.first.map { $0 as NSView } ?? (cancel.map { $0 as NSView } ?? confirm)
        layout()
    }

    private func configure(_ button: NSButton, fill: NSColor, foreground: NSColor, selector: Selector) {
        button.target = self; button.action = selector
        button.setButtonType(.momentaryPushIn)
        button.isBordered = false
        button.focusRingType = .exterior
        button.font = .systemFont(ofSize: 12, weight: .medium)
        button.attributedTitle = NSAttributedString(string: button.title, attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: foreground])
        button.wantsLayer = true
        button.layer?.cornerRadius = 5
        button.layer?.backgroundColor = fill.cgColor
        button.layer?.borderWidth = 1
        button.layer?.borderColor = (light ? NSColor.black : NSColor.white).withAlphaComponent(0.13).cgColor
        surface.addSubview(button)
    }
    private func textHeight(_ field: NSTextField, width: CGFloat) -> CGFloat {
        let font = field.font ?? NSFont.systemFont(ofSize: 13)
        let rect = (field.stringValue as NSString).boundingRect(with: NSSize(width: width, height: 10000),
                  options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font])
        return ceil(rect.height) + 4
    }
    private func layout() {
        let inner = width - 2 * padding
        var y = padding
        let titleWidth = inner - 60
        let headerHeight = max(48, textHeight(heading, width: titleWidth))
        icon.frame = NSRect(x: padding, y: y, width: 48, height: 48)
        heading.frame = NSRect(x: padding + 60, y: y + (headerHeight - textHeight(heading, width: titleWidth))/2,
                               width: titleWidth, height: textHeight(heading, width: titleWidth))
        y += headerHeight + 14
        detail.frame = NSRect(x: padding, y: y, width: inner, height: textHeight(detail, width: inner))
        y = detail.frame.maxY + 14
        for i in inputs.indices {
            labels[i].frame = NSRect(x: padding, y: y, width: inner, height: 18)
            y += 23
            inputSurfaces[i].frame = NSRect(x: padding, y: y, width: inner, height: FormMetrics.height)
            let textHeight = min(FormMetrics.height, max(20, inputs[i].intrinsicContentSize.height))
            inputs[i].frame = NSRect(x: 10, y: (FormMetrics.height - textHeight) / 2, width: inner - 20, height: textHeight)
            y += FormMetrics.height + 12
        }
        errorLabel.stringValue = errorMessage
        errorLabel.isHidden = errorMessage.isEmpty
        if !errorMessage.isEmpty {
            errorLabel.frame = NSRect(x: padding, y: y, width: inner, height: textHeight(errorLabel, width: inner))
            y = errorLabel.frame.maxY + 10
        }
        divider.frame = NSRect(x: padding, y: y, width: inner, height: 1)
        y += 13
        let buttonWidth = max(112, confirm.attributedTitle.size().width + 20)
        confirm.frame = NSRect(x: width - padding - buttonWidth, y: y, width: buttonWidth, height: FormMetrics.height)
        cancel?.frame = NSRect(x: confirm.frame.minX - 10 - 112, y: y, width: 112, height: FormMetrics.height)
        let height = y + FormMetrics.height + padding
        let previous = panel.frame
        panel.setContentSize(NSSize(width: width, height: height))
        surface.frame = NSRect(x: 0, y: 0, width: width, height: height)
        if panel.isVisible { position(center: NSPoint(x: previous.midX, y: previous.midY)) }
    }
    private func position(center: NSPoint) {
        let visible = (NSScreen.screens.first { $0.frame.contains(center) } ?? panel.screen ?? NSScreen.main)?.visibleFrame ?? panel.frame
        let frame = panel.frame
        let x = max(visible.minX, min(center.x - frame.width / 2, visible.maxX - frame.width))
        let y = max(visible.minY, min(center.y - frame.height / 2, visible.maxY - frame.height))
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }
    func run() -> Bool {
        let app = NSApplication.shared
        let parent = app.keyWindow ?? app.mainWindow
        let center = parent.map { NSPoint(x: $0.frame.midX, y: $0.frame.midY) }
            ?? NSScreen.main.map { NSPoint(x: $0.visibleFrame.midX, y: $0.visibleFrame.midY) }
        if let center { position(center: center) } else { panel.center() }
        panel.makeKeyAndOrderFront(nil)
        _ = panel.makeFirstResponder(panel.initialFirstResponder)
        highlightField(inputs.first)
        let result = app.runModal(for: panel)
        _ = panel.makeFirstResponder(nil)
        inputs.forEach { $0.stringValue = "" }
        panel.orderOut(nil); panel.close()
        return result == .OK
    }
    private func highlightField(_ input: NSSecureTextField?) {
        for i in inputs.indices { inputSurfaces[i].layer?.borderColor = (inputs[i] === input ? focusColor : fieldBorder).cgColor }
    }
    func controlTextDidBeginEditing(_ notification: Notification) { highlightField(notification.object as? NSSecureTextField) }
    func controlTextDidEndEditing(_ notification: Notification) { highlightField(nil) }
    @objc private func fieldReturn(_ sender: NSSecureTextField) {
        guard !busy, !finished, let i = inputs.firstIndex(where: { $0 === sender }) else { return }
        if i + 1 < inputs.count { _ = panel.makeFirstResponder(inputs[i + 1]); highlightField(inputs[i + 1]) }
        else if !destructive { accept(sender) }
    }
    @objc private func accept(_ sender: Any?) {
        guard !busy, !finished else { return }
        busy = true
        confirm.isEnabled = false; cancel?.isEnabled = false
        defer { busy = false; confirm.isEnabled = true; cancel?.isEnabled = true }
        // End field editing before reading stringValue; the active field editor
        // otherwise can still hold the latest typed password.
        _ = panel.makeFirstResponder(nil)
        do { try submit(inputs.map(\.stringValue)); finish(true) }
        catch {
            errorMessage = error.localizedDescription
            layout()
            _ = panel.makeFirstResponder(inputs.first.map { $0 as NSView } ?? confirm)
            highlightField(inputs.first)
        }
    }
    @objc private func reject(_ sender: Any?) { if !busy { finish(false) } }
    private func finish(_ accepted: Bool) {
        guard !finished else { return }
        finished = true
        NSApplication.shared.stopModal(withCode: accepted ? .OK : .cancel)
    }
}
