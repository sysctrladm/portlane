import AppKit
import PortlaneCore

/// Saves only the main workspace's normal content size. The Settings child
/// panel, other dialogs, and full-screen transitions never write this key.
@MainActor
final class WorkspaceWindowSizeController: NSObject {
    static let shared = WorkspaceWindowSizeController()
    private weak var workspace: NSWindow?
    private var ready = false
    private var transitioning = false

    func register(_ window: NSWindow) {
        guard workspace !== window else { return }
        if let previous = workspace {
            NotificationCenter.default.removeObserver(self, name: nil, object: previous)
        }
        workspace = window
        ready = false
        transitioning = false
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(becameKey(_:)), name: NSWindow.didBecomeKeyNotification, object: window)
        center.addObserver(self, selector: #selector(resized(_:)), name: NSWindow.didResizeNotification, object: window)
        center.addObserver(self, selector: #selector(resized(_:)), name: NSWindow.didEndLiveResizeNotification, object: window)
        for name in [NSWindow.willEnterFullScreenNotification, NSWindow.willExitFullScreenNotification] {
            center.addObserver(self, selector: #selector(willTransition(_:)), name: name, object: window)
        }
        for name in [NSWindow.didEnterFullScreenNotification, NSWindow.didExitFullScreenNotification] {
            center.addObserver(self, selector: #selector(didTransition(_:)), name: name, object: window)
        }
        center.addObserver(self, selector: #selector(willClose(_:)), name: NSWindow.willCloseNotification, object: window)
        // If the SwiftUI view was attached after its window became key, still
        // restore once, after SwiftUI's initial layout has finished.
        DispatchQueue.main.async { [weak self, weak window] in
            guard let self, let window, self.workspace === window, window.isKeyWindow else { return }
            self.restoreIfNeeded(window)
        }
    }

    @objc private func becameKey(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        DispatchQueue.main.async { [weak self, weak window] in
            guard let self, let window, self.workspace === window else { return }
            self.restoreIfNeeded(window)
        }
    }

    private func restoreIfNeeded(_ window: NSWindow) {
        guard !ready, !transitioning, !window.styleMask.contains(.fullScreen), !window.isMiniaturized else { return }
        // On first install, let the scene's default size and native placement win.
        if UserDefaults.standard.object(forKey: WorkspaceWindowLayout.storageKey) != nil {
            let content = window.contentRect(forFrameRect: window.frame)
            let decoration = CGSize(width: max(0, window.frame.width - content.width),
                                    height: max(0, window.frame.height - content.height))
            let frame = WorkspaceWindowLayout.restoredFrame(
                contentSize: WorkspaceWindowLayout.savedSize(), currentFrame: window.frame,
                decoration: decoration, minimum: window.contentMinSize,
                visibleFrame: window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame)
            if frame != window.frame { window.setFrame(frame, display: true) }
        }
        ready = true
    }

    @objc private func resized(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, workspace === window,
              ready, !transitioning, !window.styleMask.contains(.fullScreen),
              !window.isMiniaturized, !window.inLiveResize else { return }
        WorkspaceWindowLayout.save(window.contentRect(forFrameRect: window.frame).size)
    }

    @objc private func willTransition(_ notification: Notification) { transitioning = true }

    @objc private func didTransition(_ notification: Notification) {
        transitioning = false
        if let window = notification.object as? NSWindow, !window.styleMask.contains(.fullScreen) {
            restoreIfNeeded(window)
        }
    }

    @objc private func willClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, workspace === window else { return }
        NotificationCenter.default.removeObserver(self, name: nil, object: window)
        workspace = nil
        ready = false
        transitioning = false
    }
}
