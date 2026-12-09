import AppKit

/// Keep SwiftUI's window delegate behavior intact while guarding the native
/// close button and performClose. Active workspace close is routed through
/// the same application termination confirmation as Cmd-Q.
@MainActor
final class WorkspaceCloseController: NSObject, NSWindowDelegate {
    static let shared = WorkspaceCloseController()
    private weak var workspace: NSWindow?
    private weak var state: AppState?
    // NSObject's Objective-C forwarding hooks are nonisolated. AppKit invokes
    // these delegate hooks on the main thread; never mutate the delegate there.
    nonisolated(unsafe) private weak var originalDelegate: NSWindowDelegate?
    private var quitScheduled = false

    func register(_ window: NSWindow, state: AppState) {
        self.state = state
        if workspace !== window {
            if let previous = workspace, previous.delegate === self { previous.delegate = originalDelegate }
            workspace = window
            quitScheduled = false
        }
        guard window.delegate !== self else { return }
        originalDelegate = window.delegate
        window.delegate = self
    }

    override nonisolated func responds(to selector: Selector!) -> Bool {
        super.responds(to: selector) || (originalDelegate?.responds(to: selector) ?? false)
    }

    override nonisolated func forwardingTarget(for selector: Selector!) -> Any? {
        if let originalDelegate, originalDelegate.responds(to: selector) { return originalDelegate }
        return super.forwardingTarget(for: selector)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard sender === workspace else { return originalDelegate?.windowShouldClose?(sender) ?? true }
        guard state?.exitRisk.requiresConfirmation == true else {
            return originalDelegate?.windowShouldClose?(sender) ?? true
        }
        guard !quitScheduled, NSApp.modalWindow == nil,
              !NSApp.windows.contains(where: { $0.attachedSheet != nil }) else { NSSound.beep(); return false }
        quitScheduled = true
        DispatchQueue.main.async { [weak self, weak sender] in
            guard let self else { return }
            defer { self.quitScheduled = false }
            guard let sender, self.workspace === sender else { return }
            // Return false from windowShouldClose first. If the user cancels
            // termination, the original workspace and all its tabs stay open.
            NSApp.terminate(nil)
        }
        return false
    }
}
