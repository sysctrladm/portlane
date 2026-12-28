import AppKit
import Foundation
import PortlaneCore

// Prepared work must capture immutable inputs only. The returned commit is
// invoked on the main thread after the native modal run loop observes completion.
typealias VaultModalCommit = () throws -> Void
typealias VaultModalWork = () throws -> VaultModalCommit
private final class ModalResultBox: @unchecked Sendable {
    private let lock=NSLock()
    private var result:Result<VaultModalCommit,Error>?
    func store(_ value:Result<VaultModalCommit,Error>) {lock.lock();result=value;lock.unlock()}
    func take()->Result<VaultModalCommit,Error>? {lock.lock();defer{lock.unlock()};let value=result;result=nil;return value}
}

/// Main-process synchronous decisions use AppKit target/action, not a SwiftUI
/// hosting tree inside a nested modal event loop. This also avoids holding a
/// SwiftUI update transaction open while a password prompt is visible.
@MainActor enum PortlaneModal {
    private static var active = false
    private static var notices: [(title:String,message:String)] = []
    private static var noticeScheduled = false
    private static func scheduleNotice() {
        guard LocalVault.shared.unlocked,!active,!noticeScheduled,!notices.isEmpty else{return}
        noticeScheduled=true
        DispatchQueue.main.async {
            noticeScheduled=false
            guard LocalVault.shared.unlocked,!active,!notices.isEmpty else{return}
            let item=notices.removeFirst()
            _ = run(title:item.title,detail:item.message,fields:[],action:"OK",destructive:false,cancel:false){_ in}
        }
    }
    private static func run(title: String, detail: String, fields: [String], action: String,
                            destructive: Bool, cancel: Bool, returnConfirmsFocusedAction: Bool = true, compactUnlock: Bool = false, authenticationCard: Bool = false, biometric: (() throws -> Void)? = nil,
                            prepare: (([String]) throws -> VaultModalWork)? = nil, submit: @escaping ([String]) throws -> Void) -> Bool {
        precondition(Thread.isMainThread)
        guard (LocalVault.shared.unlocked || title == "Quit Portlane"),!active else { return false }
        active = true
        defer { active = false; scheduleNotice() }
        let dialog = NativePortlaneDialog(title: title, detail: detail, fields: fields, action: action,
                                         destructive: destructive, hasCancel: cancel, returnConfirmsFocusedAction: returnConfirmsFocusedAction, compactUnlock: compactUnlock, authenticationCard: authenticationCard, biometric: biometric, prepare:prepare, submit: submit)
        return dialog.run()
    }
    static func confirm(title: String, message: String, action: String, destructive: Bool = false,
                        returnConfirmsFocusedAction: Bool = true) -> Bool {
        run(title: title, detail: message, fields: [], action: action, destructive: destructive, cancel: true,
            returnConfirmsFocusedAction: returnConfirmsFocusedAction) { _ in }
    }
    static func notice(title: String, message: String) {
        // Do not repeatedly poll a password modal or enqueue duplicate notices.
        if !notices.contains(where:{$0.title==title && $0.message==message}) {
            if notices.count < 32 {notices.append((title,message))}
        }
        scheduleNotice()
    }
    static func passwords(title: String, detail: String, fields: [String], action: String,
                          destructive: Bool = false, submit: @escaping ([String]) throws -> Void) -> Bool {
        run(title: title, detail: detail, fields: fields, action: action,
            destructive: destructive, cancel: true, submit: submit)
    }
    static func preparedPasswords(title:String,detail:String,fields:[String],action:String,destructive:Bool=false,authenticationCard:Bool=false,
                                  prepare:@escaping ([String])throws->VaultModalWork)->Bool {
        run(title:title,detail:detail,fields:fields,action:action,destructive:destructive,cancel:true,authenticationCard:authenticationCard,prepare:prepare){_ in}
    }
    /// A single native modal owns both password and explicit biometric actions.
    static func unlockVault(biometric: (() throws -> Void)?, prepare: @escaping (String) throws -> VaultModalWork) -> Bool {
        run(title: "Unlock Credential Vault", detail: "Unlock your saved connection credentials to continue.",
            fields: ["Master Password"], action: "Unlock Vault", destructive: false, cancel: true,
            compactUnlock: true, biometric: biometric, prepare:{values in try prepare(values[0])}) {_ in}
    }

}

private final class DialogSurface: NSView {
    override var isFlipped: Bool { true }
}

/// AppKit's default button focus eligibility follows the system keyboard
/// navigation preference. Dialog actions must remain reachable with Tab.
@MainActor private final class DialogKeyboardButton: NSButton {
    private var unfocusedBorder: CGColor?
    private var unfocusedWidth: CGFloat = 0
    private var showingKeyboardFocus = false
    var keyboardFocusColor: NSColor = .controlAccentColor

    override var acceptsFirstResponder: Bool { isEnabled && !isHiddenOrHasHiddenAncestor }

    func displayKeyboardFocus(_ focused: Bool) {
        if focused && !showingKeyboardFocus {
            wantsLayer = true
            unfocusedBorder = layer?.borderColor
            unfocusedWidth = layer?.borderWidth ?? 0
            layer?.borderColor = keyboardFocusColor.cgColor
            layer?.borderWidth = 2
            showingKeyboardFocus = true
        } else if !focused && showingKeyboardFocus {
            layer?.borderColor = unfocusedBorder
            layer?.borderWidth = unfocusedWidth
            showingKeyboardFocus = false
        }
    }
    override func becomeFirstResponder() -> Bool {
        guard acceptsFirstResponder else { return false }
        // The panel handles Tab and Space explicitly for these buttons.
        displayKeyboardFocus(true)
        return true
    }
    override func resignFirstResponder() -> Bool {
        displayKeyboardFocus(false)
        return true
    }
}

/// Route keys only inside this modal window, never through an application-wide
/// event monitor. Return confirms only a deliberately focused action;
/// Escape always retains cancellation.
@MainActor private final class PortlaneDialogPanel: PortlanePopupPanel {
    weak var cancelActionButton: NSButton?
    weak var confirmActionButton: NSButton?
    var safeCancel: (() -> Void)?
    var keyboardViews: (() -> [NSView])?
    private weak var pendingSpaceButton: DialogKeyboardButton?
    private var pendingButtonKey: UInt16?
    // All button-only confirmations share the same safe focus policy.
    weak var returnConfirmationButton: DialogKeyboardButton?
    private var returnActivation = ModalReturnActivation()

    private var returnConfirmationFocused: Bool {
        guard let button = returnConfirmationButton else { return false }
        return ownsFocus(button) && isEligible(button)
    }

    private func isEligible(_ view: NSView) -> Bool {
        guard view.window === self, !view.isHiddenOrHasHiddenAncestor else { return false }
        if let field = view as? NSTextField { return field.isEnabled && field.isEditable }
        if let button = view as? DialogKeyboardButton { return button.isEnabled }
        return false
    }
    private func ownsFocus(_ view: NSView) -> Bool {
        if firstResponder === view { return true }
        // NSTextField edits through a shared field editor, not the field itself.
        if let field = view as? NSTextField, let editor = field.currentEditor() {
            return firstResponder === editor
        }
        return false
    }
    private func traverse(backwards: Bool) {
        let views = keyboardViews?() ?? []
        let candidates = ModalKeyboardTraversal.candidates(
            current: views.firstIndex(where: ownsFocus), eligible: views.map(isEligible), backwards: backwards)
        for index in candidates {
            let view = views[index]
            if ownsFocus(view) { return }
            // makeFirstResponder may report success even if the view refuses.
            // Verify the actual responder, including the field editor.
            if makeFirstResponder(view), ownsFocus(view) { return }
        }
    }
    override func resignKey() {
        pendingSpaceButton = nil
        returnActivation.cancel()
        super.resignKey()
    }
    override func sendEvent(_ event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        // Consume both halves of Return/Enter. Waiting for release avoids
        // forwarding the held key's repeat events into the terminal.
        if returnConfirmationButton != nil, (event.type == .keyDown || event.type == .keyUp),
           [36, 76].contains(event.keyCode) {
            if event.type == .keyDown, modifiers.isEmpty {
                pendingSpaceButton = nil
                returnActivation.press(key: event.keyCode, repeated: event.isARepeat,
                                       confirmationFocused: returnConfirmationFocused)
                return
            }
            if event.type == .keyUp {
                let action = returnActivation.release(key: event.keyCode,
                    eligible: modifiers.isEmpty && isKeyWindow,
                    confirmationFocused: returnConfirmationFocused)
                switch action {
                case .confirm: returnConfirmationButton?.performClick(nil)
                case .cancel: safeCancel?()
                case nil: break
                }
                return
            }
        }
        if event.type == .keyDown {
            returnActivation.cancel()
            if let safeCancel, modifiers.isEmpty, event.keyCode == 53 {
                pendingSpaceButton = nil
                safeCancel()
                return
            }
            if event.keyCode == 48, modifiers.isEmpty || modifiers == .shift {
                pendingSpaceButton = nil
                traverse(backwards: modifiers == .shift)
                return
            }
            // Horizontal arrows navigate only the final action buttons, never
            // text fields, password visibility controls or biometric controls.
            if [123, 124].contains(event.keyCode), modifiers.isEmpty {
                if let left = cancelActionButton, let right = confirmActionButton,
                   ownsFocus(left) || ownsFocus(right) {
                    pendingSpaceButton = nil
                    let target = event.keyCode == 123 ? left : right
                    if isEligible(target) { _ = makeFirstResponder(target) }
                    return
                }
            }
            if [49, 36, 76].contains(event.keyCode), modifiers.isEmpty,
               let button = firstResponder as? DialogKeyboardButton {
                // Require a complete, non-repeated key press on the same
                // enabled button. No action is executed merely by focusing it.
                if !event.isARepeat { pendingSpaceButton = isEligible(button) ? button : nil; pendingButtonKey = event.keyCode }
                return
            }
            pendingSpaceButton = nil
        } else if event.type == .keyUp, event.keyCode == pendingButtonKey,
                  let button = pendingSpaceButton {
            pendingSpaceButton = nil
            if modifiers.isEmpty, isKeyWindow, ownsFocus(button), isEligible(button) {
                button.performClick(nil)
            }
            return
        } else if [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(event.type) {
            pendingSpaceButton = nil
            returnActivation.cancel()
        }
        super.sendEvent(event)
    }
}

@MainActor private final class NativePortlaneDialog: NSObject, NSTextFieldDelegate {
    private let panel: PortlaneDialogPanel
    private let surface = DialogSurface()
    private let heading: NSTextField
    private let detail: NSTextField
    private let errorLabel = NSTextField(wrappingLabelWithString: "")
    private let divider = NSView()
    private var labels: [NSTextField] = []
    private var inputs: [NSTextField] = []
    private var eyes: [NSButton] = []
    private var inputSurfaces: [DialogSurface] = []
    private var focusColor = NSColor.controlAccentColor
    private var palette: InterfacePalette { InterfacePalette(light: light) }
    private var fieldBorder: NSColor { palette.nativeGray(palette.neutralInk).withAlphaComponent(InterfacePalette.fieldBorderOpacity) }
    private let confirm: NSButton
    private var unlockEnabledTitle: NSAttributedString?
    private var disabledUnlockLabel: NSTextField?
    private var confirmFill: CGColor?
    private var cancelEnabledTitle: NSAttributedString?
    private var disabledCancelLabel: NSTextField?
    private var cancelFill: CGColor?
    private let cancel: NSButton?
    private let destructive: Bool
    private let submit: ([String]) throws -> Void
    private let prepare: (([String]) throws -> VaultModalWork)?
    private let light: Bool
    private let compactUnlock: Bool
    private let authenticationCard: Bool
    private let biometric: (() throws -> Void)?
    private var fingerprint: NSButton?
    private var fingerprintSeparator: NSView?
    private var busy = false
    private var finished = false
    private var explicitlyAccepted = false
    private var errorMessage = ""
    private let width: CGFloat
    private var padding: CGFloat { PortlanePopupDesign.padding }

    init(title: String, detail: String, fields: [String], action: String, destructive: Bool,
         hasCancel: Bool, returnConfirmsFocusedAction: Bool, compactUnlock: Bool, authenticationCard: Bool, biometric: (() throws -> Void)?, prepare: (([String]) throws -> VaultModalWork)?, submit: @escaping ([String]) throws -> Void) {
        self.destructive = destructive; self.submit = submit; self.prepare = prepare
        self.compactUnlock = compactUnlock; self.biometric = biometric
        self.authenticationCard = authenticationCard
        width = authenticationCard ? 400 : (fields.isEmpty || compactUnlock ? PortlaneDialogMetrics.width : 460)
        light = InterfaceThemePreference.isLight()
        panel = PortlaneDialogPanel(contentRect: NSRect(x: 0, y: 0, width: width, height: 240),
                        styleMask: [.borderless], backing: .buffered, defer: false)
        heading = NSTextField(wrappingLabelWithString: PortlanePopupDesign.displayTitle(title))
        self.detail = NSTextField(wrappingLabelWithString: detail)
        confirm = DialogKeyboardButton(title: action, target: nil, action: nil)
        cancel = hasCancel ? DialogKeyboardButton(title: "Cancel", target: nil, action: nil) : nil
        super.init()
        panel.configurePopup(title: title, light: light)
        panel.installPopupSurface(surface, light: light)
        panel.autorecalculatesKeyViewLoop = false
        heading.font = .systemFont(ofSize: PortlaneDialogMetrics.titleSize, weight: .semibold)
        heading.textColor = palette.nativeGray(palette.text)
        self.detail.textColor = palette.nativeGray(palette.muted)
        self.detail.font = .systemFont(ofSize: PortlaneDialogMetrics.bodySize)
        errorLabel.font = .systemFont(ofSize: 12)
        errorLabel.textColor = light ? nativeColor("B42332") : nativeColor("E06C75")
        errorLabel.isHidden = true
        for line in [divider] {
            line.wantsLayer = true
            line.layer?.backgroundColor = palette.nativeGray(palette.border).cgColor
            line.setAccessibilityElement(false)
        }
        [heading, self.detail, errorLabel, divider].forEach { surface.addSubview($0) }
        let requested = UserDefaults.standard.string(forKey: "accentColor") ?? "54DFBB"
        let accent = AppAppearance.accents.contains { $0.1 == requested } ? requested : "54DFBB"
        focusColor = nativeColor(light && accent == "54DFBB" ? "18765E" : accent)
        for name in fields {
            let label = NSTextField(labelWithString: name)
            label.font = authenticationCard ? .systemFont(ofSize: VaultAccessCardMetrics.labelSize) : .systemFont(ofSize: 13, weight: .medium)
            label.textColor = palette.nativeGray((compactUnlock || authenticationCard) ? palette.muted : palette.text)
            let input = NSSecureTextField()
            input.font = .systemFont(ofSize: 13)
            input.textColor = palette.nativeGray(palette.text)
            input.placeholderString = (compactUnlock || authenticationCard) ? nil : name
            input.setAccessibilityLabel(name)
            input.target = self; input.action = #selector(fieldReturn(_:))
            input.isEditable = true; input.isSelectable = true
            input.isBezeled = false; input.isBordered = false; input.drawsBackground = false
            // Keep AppKit's native single-line editing geometry.
            input.cell?.wraps = false
            input.cell?.isScrollable = true
            input.cell?.usesSingleLineMode = true
            input.focusRingType = .none; input.cell?.focusRingType = .none
            input.delegate = self
            let fieldSurface = DialogSurface()
            fieldSurface.wantsLayer = true
            fieldSurface.layer?.cornerRadius = FormMetrics.radius
            fieldSurface.layer?.backgroundColor = palette.nativeGray(palette.fieldFill).cgColor
            fieldSurface.layer?.borderWidth = 1
            fieldSurface.layer?.borderColor = fieldBorder.cgColor
            labels.append(label); inputs.append(input); inputSurfaces.append(fieldSurface)
            surface.addSubview(label); surface.addSubview(fieldSurface); fieldSurface.addSubview(input)
            let eye = DialogKeyboardButton(image: FormMenuAnchor.menuIcon(.eye), target:self, action:#selector(togglePassword(_:)))
            eye.isBordered=false;eye.focusRingType = .none;eye.keyboardFocusColor=focusColor;eye.imagePosition = .imageOnly;eye.tag=inputs.count-1
            eye.contentTintColor=palette.nativeGray(palette.muted);eye.toolTip="Show Password";eye.setAccessibilityLabel("Show Password")
            eyes.append(eye);fieldSurface.addSubview(eye)
        }
        if compactUnlock, biometric != nil, let fieldSurface = inputSurfaces.first,
           let image = InterfaceGlyphDrawing.biometricImage() {
            let button = DialogKeyboardButton(image: image, target: self, action: #selector(acceptBiometric(_:)))
            button.imagePosition = .imageOnly
            button.isBordered = false; button.focusRingType = .none; button.keyboardFocusColor = focusColor
            button.contentTintColor = palette.nativeGray(palette.muted)
            button.toolTip = "Unlock With Touch ID"
            button.setAccessibilityLabel("Unlock With Touch ID")
            let separator = NSView()
            separator.wantsLayer = true
            separator.layer?.backgroundColor = fieldBorder.cgColor
            separator.setAccessibilityElement(false)
            fieldSurface.addSubview(separator)
            fingerprintSeparator = separator
            fieldSurface.addSubview(button); fingerprint = button
        }
        configure(confirm, fill: nativeColor(destructive ? PortlaneDialogMetrics.destructiveHex : accent), foreground: NSColor.black.withAlphaComponent(0.88), selector: #selector(accept(_:)))
        confirmFill=confirm.layer?.backgroundColor
        if compactUnlock || authenticationCard || !light {
            // Fade only the background, not the label. AppKit also dims disabled
            // button cells, so draw the disabled title as a separate label.
            unlockEnabledTitle = confirm.attributedTitle
            confirm.setAccessibilityLabel(action)
            let label = NSTextField(labelWithString: action)
            label.font = .systemFont(ofSize: 12, weight: .medium)
            label.alignment = .center
            label.textColor = palette.nativeGray(light ? palette.disabledUnlockInk(accentRGB: UInt32(accent, radix: 16) ?? 0x54DFBB) : InterfacePalette.disabledDarkButtonText)
            label.setAccessibilityElement(false)
            label.isHidden = true
            surface.addSubview(label)
            disabledUnlockLabel = label
        }
        if let cancel {
            configure(cancel, fill: palette.nativeGray(palette.neutralInk).withAlphaComponent(InterfacePalette.buttonFillOpacity), foreground: palette.nativeGray(palette.text), selector: #selector(reject(_:)))
            cancel.keyEquivalent = "\u{1b}"
            if !light {
                cancelEnabledTitle=cancel.attributedTitle;cancelFill=cancel.layer?.backgroundColor
                cancel.setAccessibilityLabel(cancel.title)
                let label=NSTextField(labelWithString:cancel.title)
                label.font = .systemFont(ofSize:12,weight:.medium);label.alignment = .center
                label.textColor=palette.nativeGray(InterfacePalette.disabledDarkButtonText)
                label.setAccessibilityElement(false);label.isHidden=true;surface.addSubview(label);disabledCancelLabel=label
            }
        } else { confirm.keyEquivalent = "\u{1b}" }
        // Return is routed by the panel, not a competing default key equivalent.
        if inputs.isEmpty && cancel != nil {
            panel.safeCancel = { [weak self] in self?.reject(nil) }
            if returnConfirmsFocusedAction {
                panel.returnConfirmationButton = confirm as? DialogKeyboardButton
            }
        }
        panel.cancelActionButton = cancel
        panel.confirmActionButton = confirm
        panel.keyboardViews = { [weak self] in self?.orderedKeyboardViews() ?? [] }
        rebuildKeyViewLoop()
        // Start on the safe action, never on an invisible background stop.
        panel.initialFirstResponder = inputs.first.map { $0 as NSView } ?? (cancel.map { $0 as NSView } ?? confirm)
        layout()
        updateActions()
    }

    private func orderedKeyboardViews() -> [NSView] {
        inputs.indices.flatMap { [inputs[$0] as NSView, eyes[$0] as NSView] }
            + (fingerprint.map { [$0 as NSView] } ?? [])
            + (cancel.map { [$0 as NSView] } ?? []) + [confirm]
    }
    private func rebuildKeyViewLoop() {
        let views = orderedKeyboardViews()
        for i in views.indices { views[i].nextKeyView = views[(i + 1) % views.count] }
    }
    private func configure(_ button: NSButton, fill: NSColor, foreground: NSColor, selector: Selector) {
        button.target = self; button.action = selector
        button.setButtonType(.momentaryPushIn)
        button.isBordered = false
        button.focusRingType = .none
        (button as? DialogKeyboardButton)?.keyboardFocusColor = focusColor
        button.font = .systemFont(ofSize: 12, weight: .medium)
        button.attributedTitle = NSAttributedString(string: button.title, attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: foreground])
        button.wantsLayer = true
        button.layer?.cornerRadius = 5
        button.layer?.backgroundColor = fill.cgColor
        button.layer?.borderWidth = 1
        button.layer?.borderColor = palette.nativeGray(palette.neutralInk).withAlphaComponent(InterfacePalette.buttonBorderOpacity).cgColor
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
        let titleHeight = textHeight(heading, width: inner)
        let headerHeight = max(PortlanePopupDesign.headerHeight, titleHeight)
        heading.frame = NSRect(x: padding, y: y + (headerHeight-titleHeight)/2,
                               width: inner, height: titleHeight)
        panel.dragHeaderHeight = padding + headerHeight
        y += headerHeight + PortlanePopupDesign.spacing
        detail.frame = NSRect(x: padding, y: y, width: inner, height: textHeight(detail, width: inner))
        y = detail.frame.maxY + (inputs.isEmpty ? 0 : PortlanePopupDesign.spacing)
        for i in inputs.indices {
            let labelHeight: CGFloat = authenticationCard ? 15 : 18
            labels[i].frame = NSRect(x: padding, y: y, width: inner, height: labelHeight)
            y += labelHeight + VaultAccessCardMetrics.labelGap
            inputSurfaces[i].frame = NSRect(x: padding, y: y, width: inner, height: FormMetrics.height)
            // The surrounding border is 34 pt, not the native text cell.
            // Avoid adding unused vertical space inside the editing control.
            let input = inputs[i]
            let nativeHeight = input.cell?.cellSize.height ?? input.intrinsicContentSize.height
            let fittingHeight = input.intrinsicContentSize.height
            let font = input.font ?? .systemFont(ofSize: 13)
            let textHeight = VaultFieldAccessoryLayout.singleLineHeight(
                nativeHeight: nativeHeight, fittingHeight: fittingHeight,
                fallbackHeight: font.ascender - font.descender + font.leading,
                fieldHeight: FormMetrics.height)
            let hasBiometric = fingerprint != nil && i == 0
            inputs[i].frame = VaultFieldAccessoryLayout.textFrame(width: inner, height: FormMetrics.height,
                                                                  textHeight: textHeight, hasBiometric: hasBiometric)
            eyes[i].frame = VaultFieldAccessoryLayout.eyeFrame(width: inner, height: FormMetrics.height,
                                                               hasBiometric: hasBiometric)
            if hasBiometric {
                fingerprint?.frame = VaultFieldAccessoryLayout.buttonFrame(width: inner, height: FormMetrics.height)
                fingerprintSeparator?.frame = VaultFieldAccessoryLayout.separatorFrame(width: inner, height: FormMetrics.height)
            }
            y += FormMetrics.height + (i == inputs.count - 1 ? 0 : 12)
        }
        errorLabel.stringValue = errorMessage
        errorLabel.isHidden = errorMessage.isEmpty
        if !errorMessage.isEmpty {
            y += 10
            errorLabel.frame = NSRect(x: padding, y: y, width: inner, height: textHeight(errorLabel, width: inner))
            y = errorLabel.frame.maxY
        }
        y += PortlanePopupDesign.spacing
        divider.frame = NSRect(x: padding, y: y, width: inner, height: 1)
        y += 1 + PortlanePopupDesign.spacing
        let minimum = PortlaneDialogMetrics.minimumActionWidth
        let buttonWidth = authenticationCard ? (inner - PortlaneDialogMetrics.actionGap) / 2 : max(minimum, ceil((unlockEnabledTitle ?? confirm.attributedTitle).size().width + 20))
        confirm.frame = NSRect(x: width - padding - buttonWidth, y: y, width: buttonWidth, height: FormMetrics.height)
        if let label = disabledUnlockLabel {
            let height = label.intrinsicContentSize.height
            label.frame = NSRect(x: confirm.frame.minX, y: confirm.frame.midY - height / 2,
                                 width: confirm.frame.width, height: height)
        }
        let cancelWidth = authenticationCard ? buttonWidth : minimum
        cancel?.frame = NSRect(x: confirm.frame.minX - PortlaneDialogMetrics.actionGap - cancelWidth, y: y, width: cancelWidth, height: FormMetrics.height)
        if let cancel,let label=disabledCancelLabel {
            let h=label.intrinsicContentSize.height
            label.frame=NSRect(x:cancel.frame.minX,y:cancel.frame.midY-h/2,width:cancel.frame.width,height:h)
        }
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
        let previousResponder = parent?.firstResponder
        let center = parent.map { NSPoint(x: $0.frame.midX, y: $0.frame.midY) }
            ?? NSScreen.main.map { NSPoint(x: $0.visibleFrame.midX, y: $0.visibleFrame.midY) }
        if let center { position(center: center) } else { panel.center() }
        panel.level = .normal
        if let parent {parent.addChildWindow(panel,ordered:.above)}
        panel.makeKeyAndOrderFront(nil)
        _ = panel.makeFirstResponder(panel.initialFirstResponder)
        highlightField(inputs.first)
        let result = app.runModal(for: panel)
        finished=true
        _ = panel.makeFirstResponder(nil)
        inputs.forEach { $0.stringValue = "" }
        parent?.removeChildWindow(panel)
        panel.orderOut(nil); panel.close()
        if let parent, parent.isVisible, NSApp.isActive {
            parent.makeKey()
            if let previousResponder { _ = parent.makeFirstResponder(previousResponder) }
        }
        // A system modal response by itself is not explicit consent.
        return explicitlyAccepted && result == .OK
    }
    private func highlightField(_ input: NSTextField?) {
        for i in inputs.indices { inputSurfaces[i].layer?.borderColor = (inputs[i] === input ? focusColor : fieldBorder).cgColor }
    }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        let command = NSStringFromSelector(commandSelector)
        if ["insertLineBreak:", "insertNewlineIgnoringFieldEditor:", "insertParagraphSeparator:"].contains(command) { return true }
        return false
    }
    func controlTextDidBeginEditing(_ notification: Notification) { highlightField(notification.object as? NSTextField) }
    func controlTextDidEndEditing(_ notification: Notification) { highlightField(nil); updateActions() }
    func controlTextDidChange(_ notification: Notification) { updateActions() }
    private func updateActions() {
        let text = inputs.first.map { $0.currentEditor()?.string ?? $0.stringValue } ?? ""
        confirm.isEnabled = !busy && !finished && (!(compactUnlock || authenticationCard) || !text.isEmpty)
        cancel?.isEnabled = !busy && !finished
        fingerprint?.isEnabled = !busy && !finished
        eyes.forEach{$0.isEnabled = !busy && !finished}
        confirm.alphaValue = confirm.isEnabled || !light ? 1 : 0.5
        if !light {
            confirm.layer?.backgroundColor=confirm.isEnabled ? confirmFill : palette.nativeGray(InterfacePalette.disabledDarkButtonFill).cgColor
            if let cancel,let title=cancelEnabledTitle,let label=disabledCancelLabel {
                cancel.attributedTitle=cancel.isEnabled ? title : NSAttributedString(string:"")
                cancel.layer?.backgroundColor=cancel.isEnabled ? cancelFill : palette.nativeGray(InterfacePalette.disabledDarkButtonFill).cgColor
                label.isHidden=cancel.isEnabled
            }
        }
        if let title = unlockEnabledTitle, let label = disabledUnlockLabel {
            let enabled = confirm.isEnabled
            confirm.attributedTitle = enabled ? title : NSAttributedString(string: "")
            label.isHidden = enabled
        }
        inputs.forEach{if $0.isEditable != (!busy && !finished) {$0.isEditable = !busy && !finished}}
        for case let button as DialogKeyboardButton in orderedKeyboardViews() {
            button.displayKeyboardFocus(button.isEnabled && panel.firstResponder === button)
        }
    }
    @objc private func togglePassword(_ sender:NSButton) {
        guard !busy,!finished,inputs.indices.contains(sender.tag) else {return}
        let i=sender.tag,old=inputs[i],reveal=old is NSSecureTextField
        _ = panel.makeFirstResponder(nil)
        let next:NSTextField = reveal ? NSTextField() : NSSecureTextField()
        next.stringValue=old.stringValue;old.stringValue=""
        next.font=old.font;next.textColor=old.textColor;next.placeholderString=old.placeholderString
        next.setAccessibilityLabel(labels[i].stringValue);next.target=self;next.action=#selector(fieldReturn(_:));next.delegate=self
        next.isEditable=true;next.isSelectable=true;next.isBezeled=false;next.isBordered=false;next.drawsBackground=false
        next.cell?.wraps=false;next.cell?.isScrollable=true;next.cell?.usesSingleLineMode=true;next.focusRingType = .none;next.cell?.focusRingType = .none
        old.removeFromSuperview();inputs[i]=next;inputSurfaces[i].addSubview(next,positioned:.below,relativeTo:sender)
        sender.contentTintColor=reveal ? focusColor : palette.nativeGray(palette.muted)
        sender.toolTip=reveal ? "Hide Password" : "Show Password";sender.setAccessibilityLabel(sender.toolTip ?? "Show Password")
        rebuildKeyViewLoop()
        layout();_ = panel.makeFirstResponder(next);highlightField(next)
    }
    @objc private func acceptBiometric(_ sender: Any?) {
        guard !busy, !finished, let biometric else { return }
        busy = true; updateActions()
        defer { busy = false; updateActions() }
        do { try biometric(); finish(true) }
        catch {
            // The native authentication prompt can be cancelled or the device
            // key may no longer be usable. Never dismiss the password fallback.
            errorMessage = "Touch ID did not unlock the vault. Use your Master Password or try again."
            layout()
            panel.makeKeyAndOrderFront(nil)
            _ = panel.makeFirstResponder(inputs.first.map { $0 as NSView })
            highlightField(inputs.first)
        }
    }
    @objc private func fieldReturn(_ sender: NSTextField) {
        guard !busy, !finished, let i = inputs.firstIndex(where: { $0 === sender }) else { return }
        if i + 1 < inputs.count { _ = panel.makeFirstResponder(inputs[i + 1]); highlightField(inputs[i + 1]) }
        else if !destructive { accept(sender) }
    }
    @objc private func accept(_ sender: Any?) {
        guard !busy, !finished, confirm.isEnabled else { return }
        // Commit the field editor before disabling inputs.
        _ = panel.makeFirstResponder(nil)
        let values=inputs.map(\.stringValue)
        guard values.allSatisfy({ SingleLineInput.replacement($0, policy: .reject) != nil }) else {
            errorMessage = "Input must be a single line."; layout(); return
        }
        busy = true; updateActions()
        do {
            if let prepare {
                let work=try prepare(values)
                errorLabel.textColor = palette.nativeGray(palette.muted)
                errorMessage="Working…";layout()
                let result=ModalResultBox()
                DispatchQueue.global(qos:.userInitiated).async {result.store(Result{try work()})}
                // AppKit modal mode is explicit: a normal main-queue callback
                // alone need not be drained during a synchronous modal loop.
                let timer=Timer(timeInterval:0.05,repeats:true){[weak self] timer in
                    guard let value=result.take() else{return};timer.invalidate()
                    MainActor.assumeIsolated {self?.complete(value)}
                }
                RunLoop.main.add(timer,forMode:.modalPanel)
                RunLoop.main.add(timer,forMode:.common)
                return
            }
            try submit(values);finish(true)
        } catch {showFailure(error)}
        busy=false;updateActions()
    }
    private func complete(_ result:Result<VaultModalCommit,Error>) {
        guard !finished else{return}
        do {try result.get()();finish(true)} catch {showFailure(error)}
        busy=false;updateActions()
    }
    private func showFailure(_ error:Error) {
        busy=false;updateActions()
        errorLabel.textColor=light ? nativeColor("B42332") : nativeColor("E06C75")
        errorMessage=error.localizedDescription;layout()
        _ = panel.makeFirstResponder(inputs.first.map{$0 as NSView} ?? confirm)
        highlightField(inputs.first)
    }
    @objc private func reject(_ sender: Any?) { if !busy { finish(false) } }
    private func finish(_ accepted: Bool) {
        guard !finished else { return }
        explicitlyAccepted = accepted
        finished = true
        NSApplication.shared.stopModal(withCode: accepted ? .OK : .cancel)
    }
}
