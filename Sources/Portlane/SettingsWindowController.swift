import AppKit
import SwiftUI
import PortlaneCore

/// Capture the actual workspace window, rather than whichever window happens
/// to be key when Settings is invoked (e.g. a password prompt or another sheet).
struct WorkspaceWindowAnchor: NSViewRepresentable {
    let state: AppState
    @AppStorage(InterfaceThemePreference.key) private var light = InterfaceThemePreference.defaultLight
    func makeNSView(context: Context) -> NSView {
        let anchor = Anchor(frame: .zero)
        anchor.state = state
        anchor.light = light
        return anchor
    }
    func updateNSView(_ nsView: NSView, context: Context) {
        guard let anchor = nsView as? Anchor else { return }
        anchor.light = light
        guard let window = anchor.window else { return }
        anchor.applyChrome(to: window)
        WorkspaceCloseController.shared.register(window, state: state)
    }

    private final class Anchor: NSView {
        weak var state: AppState?
        var light = InterfaceThemePreference.defaultLight

        // Keep the native title bar geometry and controls; only theme its surface.
        func applyChrome(to window: NSWindow) {
            let name: NSAppearance.Name = light ? .aqua : .darkAqua
            if window.appearance?.name != name { window.appearance = NSAppearance(named: name) }
            let palette = InterfacePalette(light: light)
            let background = palette.nativeGray(palette.panel)
            if window.backgroundColor != background { window.backgroundColor = background }
            if !window.titlebarAppearsTransparent { window.titlebarAppearsTransparent = true }
            // The root content draws the separator; avoid a duplicate native line.
            if window.titlebarSeparatorStyle != .none { window.titlebarSeparatorStyle = .none }
        }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window {
                applyChrome(to: window)
                WorkspaceWindowSizeController.shared.register(window)
                SettingsWindowController.shared.registerWorkspace(window)
                WorkspacePromptBridge.register(window)
                if let state { WorkspaceCloseController.shared.register(window, state: state) }
            }
        }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

/// Retain Close Window and Done even without a native close button.
@MainActor private final class SettingsPanel: PortlanePopupPanel {
    override func performClose(_ sender: Any?) {
        guard attachedSheet == nil, NSApp.modalWindow == nil else { return }
        close()
    }
}

/// One non-floating, app-owned child panel. Native child-window ordering keeps
/// it above the workspace, but never forces it above unrelated applications.
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowController()
    private weak var workspace: NSWindow?
    private var panel: SettingsPanel?

    func registerWorkspace(_ window: NSWindow) {
        guard workspace !== window else { return }
        if let old = workspace {
            NotificationCenter.default.removeObserver(self, name: nil, object: old)
            panel?.close()
            panel = nil
        }
        workspace = window
        let center = NotificationCenter.default
        for name in [NSWindow.didResizeNotification, NSWindow.didMoveNotification,
                     NSWindow.didChangeScreenNotification, NSWindow.didEnterFullScreenNotification,
                     NSWindow.didExitFullScreenNotification, NSWindow.didDeminiaturizeNotification] {
            center.addObserver(self, selector: #selector(workspaceGeometryChanged(_:)), name: name, object: window)
        }
        center.addObserver(self, selector: #selector(workspaceWillClose(_:)), name: NSWindow.willCloseNotification, object: window)
        center.addObserver(self, selector: #selector(workspaceWillMiniaturize(_:)), name: NSWindow.willMiniaturizeNotification, object: window)
    }

    func closeForVaultLock() {
        if let panel {
            if let sheet=panel.attachedSheet {panel.endSheet(sheet,returnCode:.cancel);sheet.orderOut(nil)}
            panel.close();self.panel=nil
        }
    }

    func show(state: AppState) {
        guard LocalVault.shared.unlocked else {return}
        guard let workspace, !workspace.isMiniaturized, workspace.attachedSheet == nil, NSApp.modalWindow == nil else { return }
        if let panel, panel.isVisible {
            centerPanel()
            // Do not steal focus from an active Settings sheet.
            if let sheet = panel.attachedSheet { sheet.makeKeyAndOrderFront(nil) }
            else { panel.makeKeyAndOrderFront(nil) }
            return
        }
        let size = SettingsWindowLayout.contentSize
        let window: SettingsPanel
        if let panel { window = panel }
        else {
            window = SettingsPanel(contentRect: NSRect(origin: .zero, size: size),
                                   styleMask: [.borderless], backing: .buffered, defer: false)
            window.configurePopup(title: "Portlane Settings", light: InterfaceThemePreference.isLight())
            window.dragHeaderHeight = SettingsWindowLayout.headerHeight
            window.worksWhenModal = false
            window.isFloatingPanel = false
            window.level = .normal
            window.hidesOnDeactivate = false
            window.becomesKeyOnlyIfNeeded = false
            window.contentMinSize = size
            window.contentMaxSize = size
            window.delegate = self
            let host = NSHostingController(rootView: SettingsView(state: state, close: { [weak window] in
                window?.performClose(nil)
            }))
            // The Settings layout has a fixed size, including when a section
            // changes, a sheet closes or the interface theme changes.
            host.sizingOptions = []
            window.contentViewController = host
            window.setContentSize(size)
            panel = window
        }
        updateAppearance(light: InterfaceThemePreference.isLight())
        centerPanel()
        if window.parent !== workspace { workspace.addChildWindow(window, ordered: .above) }
        window.makeKeyAndOrderFront(nil)
    }

    func updateAppearance(light: Bool) {
        guard let panel else { return }
        panel.appearance = NSAppearance(named: light ? .aqua : .darkAqua)
        if let view = panel.contentView { panel.stylePopupSurface(view, light: light) }
        panel.invalidateShadow()
    }

    private func centerPanel() {
        guard let workspace, let panel else { return }
        let screen = workspace.screen
        let visible = workspace.styleMask.contains(.fullScreen) ? screen?.frame : screen?.visibleFrame
        let origin = SettingsWindowLayout.origin(for: panel.frame.size, over: workspace.frame, visibleFrame: visible)
        if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
    }

    @objc private func workspaceGeometryChanged(_ notification: Notification) {
        // AppKit itself moves attached windows with their parent. Recenter
        // after that native move has finished, including during resizing.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.panel?.isVisible == true else { return }
            self.centerPanel()
        }
    }

    @objc private func workspaceWillMiniaturize(_ notification: Notification) {
        // Avoid leaving a settings window stranded on the desktop.
        panel?.close()
    }

    @objc private func workspaceWillClose(_ notification: Notification) {
        if let workspace { NotificationCenter.default.removeObserver(self, name: nil, object: workspace) }
        workspace = nil
        panel?.close()
        panel = nil
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.attachedSheet == nil
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === panel else { return }
        window.parent?.removeChildWindow(window)
        // Retain the Settings view for reopening so the selected section and
        // current preferences are preserved within this workspace lifetime.
    }
}
