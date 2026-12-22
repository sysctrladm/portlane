import AppKit
import SwiftUI
import PortlaneCore

/// Shared geometry for app-owned popups; decorative artwork is omitted.
enum PortlanePopupDesign {
    static let headerHeight: CGFloat = 28
    static let headerGap: CGFloat = 12
    static let padding: CGFloat = WorkspaceToolbarLayout.popupInset
    static let spacing: CGFloat = 14
    static let radius: CGFloat = 14

    static func displayTitle(_ title: String) -> String {
        title.hasSuffix("?") ? String(title.dropLast()) : title
    }
}

/// Shared in-content heading for both attached sheets and helper-process panels.
/// Functional warning icons remain; decorative application icons do not.
struct PortlanePopupHeader: View {
    let title: String
    var warning = false
    init(_ title: String, warning: Bool = false) { self.title = title; self.warning = warning }
    var body: some View {
        HStack(spacing: PortlanePopupDesign.headerGap) {
            if warning { PortlaneIcon(glyph: .warningShield, color: .red).accessibilityHidden(true) }
            Text(PortlanePopupDesign.displayTitle(title)).font(.system(size: PortlaneDialogMetrics.titleSize, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }.frame(minHeight: PortlanePopupDesign.headerHeight)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A borderless panel still needs to accept key events for text fields and
/// modal keyboard shortcuts. Only the non-interactive header can drag it.
@MainActor class PortlanePopupPanel: NSPanel {
    var dragHeaderHeight: CGFloat = 0
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    func configurePopup(title: String, light: Bool) {
        self.title = PortlanePopupDesign.displayTitle(title) // semantic name, not a visible title bar
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        worksWhenModal = true
        isRestorable = false
        isMovable = true
        isMovableByWindowBackground = false
        collectionBehavior = [.fullScreenAuxiliary, .ignoresCycle]
        appearance = NSAppearance(named: light ? .aqua : .darkAqua)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
    }

    func installPopupSurface(_ view: NSView, light: Bool, radius: CGFloat = PortlanePopupDesign.radius, fill: NSColor? = nil) {
        contentView = view
        stylePopupSurface(view, light: light, radius: radius, fill: fill)
    }

    // Style hosting-controller content without replacing its view.
    func stylePopupSurface(_ view: NSView, light: Bool, radius: CGFloat = PortlanePopupDesign.radius, fill: NSColor? = nil) {
        let palette = InterfacePalette(light: light)
        view.wantsLayer = true
        view.layer?.backgroundColor = (fill ?? palette.nativeGray(palette.panel)).cgColor
        view.layer?.cornerRadius = radius
        view.layer?.masksToBounds = true
        view.layer?.borderWidth = 0.5
        view.layer?.borderColor = palette.nativeGray(palette.border).cgColor
    }

    // Standalone askpass panels do not have SwiftUI's normal Edit menu.
    // Dispatch directly to the local field editor, never to the app-wide
    // responder chain (which could reach a terminal in the main process).
    private func routeTextEditingShortcut(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown, isKeyWindow, event.window === self,
              let editor = firstResponder as? NSTextView, editor.window === self,
              editor.isEditable, editor.isFieldEditor else { return false }
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard let key = event.charactersIgnoringModifiers?.lowercased() else { return false }
        if modifiers == [.command, .shift], key == "z" {
            editor.undoManager?.redo()
            return true
        }
        guard modifiers == .command else { return false }
        switch key {
        case "v": editor.paste(nil)
        case "c": editor.copy(nil)
        case "x": editor.cut(nil)
        case "a": editor.selectAll(nil)
        case "z": editor.undoManager?.undo()
        default: return false
        }
        // Native field editors retain their own secure copy/cut restrictions.
        return true
    }

    override func sendEvent(_ event: NSEvent) {
        if routeTextEditingShortcut(event) { return }
        if event.type == .leftMouseDown, event.clickCount == 1, dragHeaderHeight > 0, attachedSheet == nil,
           let contentView {
            let p = event.locationInWindow
            let h = contentView.bounds.height
            if p.y >= h - dragHeaderHeight && p.y <= h && p.x >= 0 && p.x <= contentView.bounds.width {
                performDrag(with: event)
                return
            }
        }
        super.sendEvent(event)
    }
}
