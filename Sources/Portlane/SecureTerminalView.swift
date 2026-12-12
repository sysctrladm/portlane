import AppKit
import SwiftTerm
import PortlaneCore

final class SecureTerminalView: LocalProcessTerminalView {
    private var selectionTimer: Timer?
    private var localDrag = false
    private var localContextClick = false
    private var localSecondaryClick = false
    private var lastDrag: NSEvent?

    // Leave mouse-aware programs in control of their own mouse events.
    private var reportsMouse: Bool { allowMouseReporting && getTerminal().mouseMode != .off }

    override func mouseDown(with event: NSEvent) {
        stopSelectionScroll()
        localDrag = false
        localContextClick = false
        guard LocalVault.shared.unlocked else { return }
        if event.modifierFlags.contains(.control), !reportsMouse {
            localContextClick = true
            showTerminalMenu(event)
            return
        }
        localDrag = !reportsMouse
        super.mouseDown(with: event)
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
        guard window != nil, LocalVault.shared.unlocked else { return }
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
        NSMenu.popUpContextMenu(menu, with: event, for: self)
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

    override func mouseDragged(with event: NSEvent) {
        guard LocalVault.shared.unlocked, !localContextClick else { stopSelectionScroll(); return }
        guard localDrag, !reportsMouse else {
            stopSelectionScroll()
            super.mouseDragged(with: event)
            return
        }
        let point = convert(event.locationInWindow, from: nil)
        guard TerminalSelectionScroll.direction(at: point, in: bounds, flipped: isFlipped) != nil else {
            stopSelectionScroll()
            super.mouseDragged(with: event)
            return
        }
        lastDrag = event
        extendSelection(at: point, event: event)
        guard selectionActive, selectionTimer == nil else { return }
        let timer = Timer(timeInterval: 0.08, repeats: true) { [weak self] timer in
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
              NSEvent.pressedMouseButtons & 1 != 0, let window, window.isKeyWindow,
              window.firstResponder === self, !isHiddenOrHasHiddenAncestor, let event = lastDrag else {
            stopSelectionScroll(); return
        }
        let point = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        guard let direction = TerminalSelectionScroll.direction(at: point, in: bounds, flipped: isFlipped) else {
            stopSelectionScroll(); return
        }
        switch direction {
        case .up: scrollUp(lines: 1)
        case .down: scrollDown(lines: 1)
        }
        extendSelection(at: point, event: event)
    }

    private func stopSelectionScroll() {
        selectionTimer?.invalidate()
        selectionTimer = nil
        lastDrag = nil
    }

    override func mouseUp(with event: NSEvent) {
        stopSelectionScroll()
        let wasLocal = localDrag
        localDrag = false
        if localContextClick { localContextClick = false; return }
        guard LocalVault.shared.unlocked else { return }
        let point = convert(event.locationInWindow, from: nil)
        if wasLocal, !reportsMouse, !bounds.contains(point),
           let release = NSEvent.mouseEvent(with: .leftMouseUp,
            location: convert(TerminalSelectionScroll.clamped(point, in: bounds), to: nil),
            modifierFlags: event.modifierFlags, timestamp: event.timestamp, windowNumber: event.windowNumber,
            context: nil, eventNumber: event.eventNumber, clickCount: event.clickCount, pressure: event.pressure) {
            super.mouseUp(with: release)
        } else { super.mouseUp(with: event) }
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        stopSelectionScroll()
        localDrag = false
        super.viewWillMove(toWindow: newWindow)
    }

    override func paste(_ sender:Any) {
        guard LocalVault.shared.unlocked else {return}
        let board=NSPasteboard.general
        let stamp=board.changeCount
        let confirm=UserDefaults.standard.object(forKey:"confirmMultilinePaste") as? Bool ?? true
        if confirm,let text=board.string(forType:.string),text.contains(where:{$0.isNewline}) {
            guard MainActor.assumeIsolated({ PortlaneModal.confirm(title:"Paste Multiple Lines?",
                message:"Pasting line breaks into a terminal may immediately execute commands. Continue only if you trust the clipboard contents.",
                action:"Paste",destructive:true) }),board.changeCount==stamp,process.running else {return}
        }
        super.paste(sender)
    }
}
