import SwiftUI
import AppKit
import PortlaneCore

struct PagedSessionTabs: View {
    let pane: Pane
    let state: AppState
    let c: Chrome
    @State private var pageAnchor: UUID?
    @StateObject private var menuAnchor = FormMenuAnchor()

    private var naturalWidths: [CGFloat] {
        // Measure both weights to avoid moving page boundaries on selection.
        let regular = NSFont.systemFont(ofSize: 12, weight: .regular)
        let medium = NSFont.systemFont(ofSize: 12, weight: .medium)
        return pane.sessions.map { session in
            let title = session.title as NSString
            let width = max(title.size(withAttributes: [.font: regular]).width,
                            title.size(withAttributes: [.font: medium]).width)
            return TabPageLayout.tabChromeWidth + ceil(width) + 2
        }
    }
    var body: some View {
        GeometryReader { geometry in
            let layout = TabPageLayout(width: geometry.size.width, naturalWidths: naturalWidths)
            let anchor = pane.sessions.firstIndex { $0.id == pageAnchor }
                ?? pane.sessions.firstIndex { $0.id == pane.selected }
            let page = layout.page(containing: anchor)
            HStack(spacing: 0) {
                if layout.showsArrows {
                    ToolButton(symbol: .chevronLeft, title: "Previous Tab Page", color: c.muted) {
                        showPage(page - 1, layout: layout)
                    }.disabled(page == 0)
                }
                if layout.pages.indices.contains(page) {
                    ForEach(layout.pages[page], id: \.index) { item in
                        let session = pane.sessions[item.index]
                        SessionTab(session: session, selected: pane.selected == session.id, c: c,
                                   select: { state.select(session, in: pane.id) },
                                   close: { state.requestClose(session, in: pane.id) })
                            .frame(width: item.width).id(session.id)
                    }
                }
                Spacer(minLength: 0)
                if layout.showsArrows {
                    ToolButton(symbol: .chevronRight, title: "Next Tab Page", color: c.muted) {
                        showPage(page + 1, layout: layout)
                    }.disabled(page + 1 >= layout.pages.count)
                }
                if layout.showsMenu {
                    ToolButton(symbol: .chevronDown, title: "All Open Tabs", color: c.muted, action: openMenu)
                        .background(FormMenuAnchorView(anchor: menuAnchor).allowsHitTesting(false).accessibilityHidden(true))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(TabPageScrollMonitor(enabled: layout.pages.count > 1) { forward in
                showPage(page + (forward ? 1 : -1), layout: layout)
            }.allowsHitTesting(false).accessibilityHidden(true))
        }
        .onChange(of: pane.selected) { _, _ in pageAnchor = nil }
        .onChange(of: pane.tabRevealRevision) { _, _ in pageAnchor = nil }
        .onChange(of: pane.sessions.map(\.id)) { _, _ in pageAnchor = nil }
    }
    private func showPage(_ index: Int, layout: TabPageLayout) {
        guard layout.pages.indices.contains(index), let first = layout.pages[index].first,
              pane.sessions.indices.contains(first.index) else { return }
        pageAnchor = pane.sessions[first.index].id
    }
    @MainActor private func openMenu() {
        menuAnchor.show(pane.sessions.map { session in
            FormMenuAnchor.Entry(title: session.title, selected: pane.selected == session.id,
                                 action: { state.select(session, in: pane.id) },
                                 glyph: session.isSerial ? .serial : session.isSFTP ? .folder : .terminal)
        }, extra: nil)
    }
}

/// Scroll handling is scoped to the strip under the pointer, not the terminal.
private struct TabPageScrollMonitor: NSViewRepresentable {
    let enabled: Bool
    let page: (Bool) -> Void
    func makeNSView(context: Context) -> ScrollRegion { ScrollRegion(frame: .zero) }
    func updateNSView(_ view: ScrollRegion, context: Context) {
        view.enabled = enabled; view.page = page
    }
    static func dismantleNSView(_ view: ScrollRegion, coordinator: ()) { view.stop() }

    final class ScrollRegion: NSView {
        var enabled = false
        var page: ((Bool) -> Void)?
        private var monitor: Any?
        private var accumulated: CGFloat = 0
        private var paged = false
        private var tracking = false
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self else { return event }
                return self.handle(event)
            }
        }
        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil; accumulated = 0; paged = false; tracking = false
        }
        private func handle(_ event: NSEvent) -> NSEvent? {
            guard enabled, let window, window.isKeyWindow, event.window === window,
                  window.attachedSheet == nil, !isHiddenOrHasHiddenAncestor else { return event }
            guard bounds.contains(convert(event.locationInWindow, from: nil)) else {
                accumulated = 0; paged = false; tracking = false; return event
            }
            if event.phase.contains(.began) || event.phase.contains(.mayBegin) {
                accumulated = 0; paged = false; tracking = false
            }
            if event.phase.contains(.ended) || event.phase.contains(.cancelled) {
                let consumed = tracking
                accumulated = 0; paged = false; tracking = false
                return consumed ? nil : event
            }
            guard event.momentumPhase.isEmpty else { return event }
            let dx = event.scrollingDeltaX
            guard abs(dx) > abs(event.scrollingDeltaY), dx != 0 else { return event }
            if event.phase.isEmpty { page?(dx < 0); return nil }
            tracking = true
            if !paged {
                accumulated += dx
                if abs(accumulated) >= 32 { page?(accumulated < 0); paged = true }
            }
            return nil
        }
    }
}
