import AppKit
import SwiftUI

/// A non-intercepting native geometry marker. One app-local monitor observes
/// mouse-down before SwiftUI's double-click, context-menu and drag recognizers.
/// The event itself is always returned unchanged, including control-click.
@MainActor
private final class SFTPRowMouseMonitor {
    static let shared = SFTPRowMouseMonitor()
    private let targets = NSHashTable<SFTPRowMouseTarget.Surface>.weakObjects()
    private var monitor: Any?

    func register(_ target: SFTPRowMouseTarget.Surface) {
        targets.add(target)
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            self?.handle(event)
            return event
        }
    }
    func unregister(_ target: SFTPRowMouseTarget.Surface) {
        targets.remove(target)
        if targets.allObjects.isEmpty, let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
    private func handle(_ event: NSEvent) {
        guard let window = event.window, window.isVisible, window.attachedSheet == nil,
              window.sheetParent == nil, NSApp.modalWindow == nil else { return }
        let hits = targets.allObjects.filter { target in
            target.window === window && !target.isHiddenOrHasHiddenAncestor &&
                target.visibleRect.contains(target.convert(event.locationInWindow, from: nil))
        }
        // A floating transfer card can overlap a file row. Its controls must
        // never change the selection of a file underneath it.
        guard !hits.contains(where: { $0.blocksRows }),
              let row = hits.first(where: { $0.onMouseDown != nil }) else { return }
        row.onMouseDown?(event)
    }
}

@MainActor
struct SFTPRowMouseTarget: NSViewRepresentable {
    var blocksRows = false
    var onMouseDown: ((NSEvent) -> Void)? = nil

    func makeNSView(context: Context) -> Surface {
        let view = Surface(frame: .zero)
        updateNSView(view, context: context)
        return view
    }
    func updateNSView(_ view: Surface, context: Context) {
        view.blocksRows = blocksRows
        view.onMouseDown = onMouseDown
    }
    static func dismantleNSView(_ view: Surface, coordinator: ()) {
        SFTPRowMouseMonitor.shared.unregister(view)
        view.onMouseDown = nil
    }
    final class Surface: NSView {
        var blocksRows = false
        var onMouseDown: ((NSEvent) -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            SFTPRowMouseMonitor.shared.unregister(self)
            if window != nil { SFTPRowMouseMonitor.shared.register(self) }
        }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
