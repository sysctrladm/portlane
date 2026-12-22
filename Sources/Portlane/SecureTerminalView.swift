import AppKit
import SwiftTerm
import PortlaneCore

final class SecureTerminalView: LocalProcessTerminalView {
    private var selectionTimer: Timer?
    private var selectionPacer = TerminalSelectionScroll.Pacer()
    private var mouseMonitor: Any?
    private var localDrag = false
    private var localContextClick = false
    private var localSecondaryClick = false
    private var lastDrag: NSEvent?

    // Leave mouse-aware programs in control of their own mouse events.
    private var reportsMouse: Bool { allowMouseReporting && getTerminal().mouseMode != .off }

    // SwiftTerm 1.10.1 exposes these three left-button methods as public,
    // not open. Let AppKit dispatch ordinary events to the inherited methods.
    // Observe only this terminal's own drag; never intercept another pane.
    private func handleLocalMouse(_ event: NSEvent) -> NSEvent? {
        guard let window, event.window === window else {
            if event.type == .leftMouseUp { stopSelectionScroll(); localDrag = false; localContextClick = false }
            return event
        }
        // Use the focused terminal only. Do not steal Ctrl-Return from an
        // application that has requested terminal mouse reporting.
        if event.type == .keyDown {
            let flags = event.modifierFlags.intersection([.control, .command, .option, .shift])
            guard (event.keyCode == 36 || event.keyCode == 76), flags == .control,
                  window.isKeyWindow, NSApp.modalWindow == nil, window.firstResponder === self,
                  LocalVault.shared.unlocked, !reportsMouse, !isHiddenOrHasHiddenAncestor else { return event }
            if !event.isARepeat, let menu = menu(for: event) {
                menu.popUp(positioning: nil, at: NSPoint(x: visibleRect.midX, y: visibleRect.midY), in: self)
            }
            return nil
        }
        let point = convert(event.locationInWindow, from: nil)
        switch event.type {
        case .leftMouseDown:
            stopSelectionScroll(); localDrag = false; localContextClick = false
            guard !isHiddenOrHasHiddenAncestor, bounds.contains(point),
                  let content = window.contentView,
                  let hit = content.hitTest(content.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow),
                  hit === self || hit.isDescendant(of: self) else { return event }
            guard LocalVault.shared.unlocked else { return nil }
            if event.modifierFlags.contains(.control), !reportsMouse {
                localContextClick = true; showTerminalMenu(event); return nil
            }
            localDrag = !reportsMouse
            return event
        case .leftMouseDragged:
            if localContextClick { return nil }
            guard localDrag else { return event }
            guard LocalVault.shared.unlocked else { stopSelectionScroll(); localDrag = false; return nil }
            guard !reportsMouse, window.firstResponder === self else { stopSelectionScroll(); return event }
            guard TerminalSelectionScroll.direction(at: point, in: bounds, flipped: isFlipped) != nil else {
                stopSelectionScroll(); return event
            }
            beginSelectionScroll(point, event: event)
            return nil
        case .leftMouseUp:
            stopSelectionScroll()
            let wasLocal = localDrag; localDrag = false
            if localContextClick { localContextClick = false; return nil }
            guard wasLocal else { return event }
            guard LocalVault.shared.unlocked else { return nil }
            if !reportsMouse, !bounds.contains(point) {
                return NSEvent.mouseEvent(with: .leftMouseUp,
                    location: convert(TerminalSelectionScroll.clamped(point, in: bounds), to: nil),
                    modifierFlags: event.modifierFlags, timestamp: event.timestamp, windowNumber: event.windowNumber,
                    context: nil, eventNumber: event.eventNumber, clickCount: event.clickCount, pressure: event.pressure) ?? event
            }
            return event
        default: return event
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        stopSelectionScroll()
        localDrag = false
        localSecondaryClick = false
        guard LocalVault.shared.unlocked else { return }
        if reportsMouse { super.rightMouseDown(with: event); return }
        localSecondaryClick = true
        showTerminalMenu(event)
    }

    override func rightMouseDragged(with event: NSEvent) {
        guard LocalVault.shared.unlocked, !localSecondaryClick else { return }
        super.rightMouseDragged(with: event)
    }

    override func rightMouseUp(with event: NSEvent) {
        if localSecondaryClick { localSecondaryClick = false; return }
        guard LocalVault.shared.unlocked else { return }
        super.rightMouseUp(with: event)
    }

    private func showTerminalMenu(_ event: NSEvent) {
        guard let menu = menu(for: event) else { return }
        // SwiftTerm owns right-button dispatch; keep this bridge for mouse events.
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    // AppKit also requests this menu for keyboard and accessibility presentation.
    override func menu(for event: NSEvent) -> NSMenu? {
        guard window != nil, LocalVault.shared.unlocked, !reportsMouse,
              !isHiddenOrHasHiddenAncestor else { return nil }
        window?.makeFirstResponder(self)
        let menu = NSMenu()
        menu.autoenablesItems = false
        func add(_ title: String, _ action: Selector, _ key: String, enabled: Bool) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.target = self
            item.isEnabled = enabled
            menu.addItem(item)
        }
        add("Copy", #selector(copyFromMenu(_:)), "c", enabled: selectionActive)
        add("Paste", #selector(pasteFromMenu(_:)), "v", enabled: process.running && NSPasteboard.general.string(forType: .string) != nil)
        menu.addItem(.separator())
        add("Select All", #selector(selectAllFromMenu(_:)), "a", enabled: true)
        return menu
    }

    @objc private func copyFromMenu(_ sender: Any) {
        guard LocalVault.shared.unlocked, selectionActive else { return }
        copy(sender)
    }
    @objc private func pasteFromMenu(_ sender: Any) {
        guard LocalVault.shared.unlocked, process.running else { return }
        paste(sender) // retain existing multiline confirmation and clipboard guard
    }
    @objc private func selectAllFromMenu(_ sender: Any) {
        guard LocalVault.shared.unlocked else { return }
        selectAll()
    }

    private func beginSelectionScroll(_ point: NSPoint, event: NSEvent) {
        lastDrag = event
        extendSelection(at: point, event: event)
        guard selectionActive, selectionTimer == nil else { return }
        let timer = Timer(timeInterval: TerminalSelectionScroll.tickInterval, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            MainActor.assumeIsolated { self.selectionScrollTick() }
        }
        selectionTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func extendSelection(at point: NSPoint, event: NSEvent) {
        let clamped = TerminalSelectionScroll.clamped(point, in: bounds)
        guard let drag = NSEvent.mouseEvent(with: .leftMouseDragged, location: convert(clamped, to: nil),
            modifierFlags: event.modifierFlags, timestamp: event.timestamp, windowNumber: event.windowNumber,
            context: nil, eventNumber: event.eventNumber, clickCount: event.clickCount, pressure: event.pressure) else { return }
        // Extend the library's existing selection anchor. Never post an event
        // globally or generate remote terminal input for local scrolling.
        super.mouseDragged(with: drag)
    }

    private func selectionScrollTick() {
        guard LocalVault.shared.unlocked, localDrag, !reportsMouse, selectionActive,
              NSEvent.pressedMouseButtons & 1 != 0, NSApp.isActive, NSApp.modalWindow == nil,
              let window, window.isKeyWindow, window.attachedSheet == nil,
              window.firstResponder === self, !isHiddenOrHasHiddenAncestor, let event = lastDrag else {
            stopSelectionScroll(); return
        }
        let point = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        guard let direction = TerminalSelectionScroll.direction(at: point, in: bounds, flipped: isFlipped) else {
            stopSelectionScroll(); return
        }
        let lines = selectionPacer.lines(direction: direction,
            distance: TerminalSelectionScroll.distance(at: point, in: bounds))
        guard lines > 0 else { return }
        switch direction {
        case .up: scrollUp(lines: lines)
        case .down: scrollDown(lines: lines)
        }
        extendSelection(at: point, event: event)
    }

    private func stopSelectionScroll() {
        selectionTimer?.invalidate()
        selectionTimer = nil
        selectionPacer.reset()
        lastDrag = nil
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        stopSelectionScroll(); localDrag = false; localContextClick = false
        if let mouseMonitor { NSEvent.removeMonitor(mouseMonitor); self.mouseMonitor = nil }
        super.viewWillMove(toWindow: newWindow)
        if newWindow != nil {
            mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp, .keyDown]) { [weak self] event in
                guard let self else { return event }
                return self.handleLocalMouse(event)
            }
        }
    }

    override func paste(_ sender:Any) {
        guard LocalVault.shared.unlocked, process.running,
              let originalWindow = window, originalWindow.attachedSheet == nil, !isHiddenOrHasHiddenAncestor else { return }
        let board = NSPasteboard.general
        let stamp = board.changeCount
        guard let text = board.string(forType: .string), !text.isEmpty else { return }
        guard text.utf8.count <= ComposerPolicy.maximumBytes, !ComposerPolicy.hasUnsafeControls(text, allowTab: true) else {
            MainActor.assumeIsolated { PortlaneModal.notice(title: "Paste Blocked", message: "Clipboard contains unsafe terminal control characters or exceeds the paste limit. Review it in a text editor first.") }
            return
        }
        let epoch = LocalVault.shared.epoch
        let confirm = UserDefaults.standard.object(forKey: "confirmMultilinePaste") as? Bool ?? true
        if confirm, text.contains(where: { $0.isNewline }) {
            let accepted = MainActor.assumeIsolated { PortlaneModal.confirm(title: "Paste Multiple Lines?",
                message: "Pasting line breaks into a terminal may immediately execute commands. Continue only if you trust the clipboard contents.",
                action: "Paste", destructive: true, returnConfirmsFocusedAction: true) }
            // Revalidate the original terminal and clipboard after the nested
            // modal loop. Never restore focus or paste after a vault lock.
            guard LocalVault.shared.unlocked, LocalVault.shared.epoch == epoch, window === originalWindow, originalWindow.attachedSheet == nil,
                  !isHiddenOrHasHiddenAncestor else { return }
            if originalWindow.isKeyWindow { originalWindow.makeFirstResponder(self) }
            guard accepted, board.changeCount == stamp, process.running else { return }
        }
        guard LocalVault.shared.unlocked, LocalVault.shared.epoch == epoch, board.changeCount == stamp, board.string(forType: .string) == text else {return}
        super.paste(sender)
    }
}
