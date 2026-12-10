import AppKit
import SwiftUI
import PortlaneCore

/// The light variant is dialog artwork only; the bundled Dock/Finder icon
/// continues to use the original Onyx image.
enum PortlanePopupDesign {
    static let iconSize: CGFloat = 48
    static let headerGap: CGFloat = 12
    static let padding: CGFloat = 22
    static let spacing: CGFloat = 14
    static let radius: CGFloat = 14

    static func displayTitle(_ title: String) -> String {
        title.hasSuffix("?") ? String(title.dropLast()) : title
    }

    @MainActor static func icon(light: Bool) -> NSImage {
        let name = light ? "Onyx" : "OnyxLight"
        return Bundle.main.url(forResource: name, withExtension: "png").flatMap { NSImage(contentsOf: $0) }
            ?? Bundle.main.url(forResource: "Onyx", withExtension: "png").flatMap { NSImage(contentsOf: $0) }
            ?? NSApplication.shared.applicationIconImage
            ?? NSImage(size: NSSize(width: iconSize, height: iconSize))
    }
}

/// Shared in-content heading for both attached sheets and helper-process panels.
/// The application identity is visible without repeating it in a title bar.
struct PortlanePopupHeader: View {
    let title: String
    var warning = false
    @AppStorage(InterfaceThemePreference.key) private var light = InterfaceThemePreference.defaultLight
    init(_ title: String, warning: Bool = false) { self.title = title; self.warning = warning }
    var body: some View {
        HStack(spacing: PortlanePopupDesign.headerGap) {
            Image(nsImage: PortlanePopupDesign.icon(light: light))
                .resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                .frame(width: PortlanePopupDesign.iconSize, height: PortlanePopupDesign.iconSize)
                .accessibilityHidden(true)
            if warning { PortlaneIcon(glyph: .warningShield, color: .red, size: 20).accessibilityHidden(true) }
            Text(PortlanePopupDesign.displayTitle(title)).font(.system(size: PortlaneDialogMetrics.titleSize, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }.frame(maxWidth: .infinity, alignment: .leading)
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
        let palette = InterfacePalette(light: light)
        view.wantsLayer = true
        view.layer?.backgroundColor = (fill ?? palette.nativeGray(palette.panel)).cgColor
        view.layer?.cornerRadius = radius
        view.layer?.masksToBounds = true
        view.layer?.borderWidth = 0.5
        view.layer?.borderColor = palette.nativeGray(palette.border).cgColor
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, event.clickCount == 1, dragHeaderHeight > 0,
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
