import SwiftUI
import AppKit
import PortlaneCore

struct PagedSessionTabs: View {
    let pane: Pane
    let state: AppState
    let c: Chrome
    @State private var pageAnchor: UUID?
    @StateObject private var menuAnchor = FormMenuAnchor()

    @StateObject private var measurements = TabTitleMeasurements()

    private var naturalWidths: [CGFloat] {
        measurements.widths(for: pane.sessions.map(\.title))
    }
    var body: some View {
        GeometryReader { geometry in
            let layout = TabPageLayout(width: geometry.size.width, naturalWidths: naturalWidths)
            let selectedIndex = pane.sessions.firstIndex { $0.id == pane.selected }
            let anchorIndex = pane.sessions.firstIndex { $0.id == pageAnchor }
            let page = anchorIndex.map { layout.page(startingAt: $0) } ?? layout.page(containing: selectedIndex)
            let snapshot = LayoutSnapshot(ids: pane.sessions.map(\.id), selected: pane.selected, layout: layout)
            HStack(spacing: 0) {
                if layout.showsArrows {
                    ToolButton(symbol: .chevronLeft, title: "Previous Tab Page", color: c.muted) {
                        showPage(page - 1, layout: layout)
                    }.disabled(page == 0)
                }
                if layout.pages.indices.contains(page) {
                    ForEach(layout.pages[page].map { item in
                        VisibleTab(session: pane.sessions[item.index], width: item.width)
                    }) { item in
                        SessionTab(session: item.session, width: item.width, selected: pane.selected == item.id, c: c,
                                   select: { state.select(item.session, in: pane.id) },
                                   close: { state.requestClose(item.session, in: pane.id) },
                                   duplicate: { state.duplicate(item.session, in: pane.id) },
                                   duplicationEnabled: state.canDuplicate(item.session, in: pane.id),
                                   closeTabs: { state.requestCloseTabs($0, around: item.session, in: pane.id) },
                                   canCloseTabs: { state.canCloseTabs($0, around: item.session, in: pane.id) })
                    }
                }
                if layout.showsArrows {
                    ToolButton(symbol: .chevronRight, title: "Next Tab Page", color: c.muted) {
                        showPage(page + 1, layout: layout)
                    }.disabled(page + 1 >= layout.pages.count)
                }
                if layout.showsMenu {
                    ToolButton(symbol: .chevronDown, title: "All Open Tabs", color: c.muted, action: openMenu)
                        .background(FormMenuAnchorView(anchor: menuAnchor).allowsHitTesting(false).accessibilityHidden(true))
                }
                // Unused natural-width space belongs after the complete tab
                // navigation group, never between a tab and its page arrow.
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(TabPageScrollMonitor(enabled: layout.showsArrows && layout.pages.count > 1) { forward in
                showPage(page + (forward ? 1 : -1), layout: layout)
            }.allowsHitTesting(false).accessibilityHidden(true))
            .onChange(of: pane.selected) { _, _ in revealSelection(layout) }
            .onChange(of: pane.tabRevealRevision) { _, _ in revealSelection(layout) }
            .onChange(of: snapshot) { old, new in
                let priorAnchor = pageAnchor
                let oldIndex = old.ids.firstIndex { $0 == priorAnchor }
                let oldPage = oldIndex.map { old.layout.page(startingAt: $0) }
                    ?? old.layout.page(containing: old.ids.firstIndex { $0 == old.selected })
                let wasVisible = old.layout.pages.indices.contains(oldPage) &&
                    old.layout.pages[oldPage].contains { old.ids[$0.index] == old.selected }
                pageAnchor = TabPageLayout.survivingAnchor(priorAnchor, old: old.ids, new: new.ids)
                // Preserve intentional browsing, but never lose a previously
                // visible selection due to resizing or changing toolbar width.
                if old.selected != new.selected || wasVisible { revealSelection(new.layout) }
            }
        }
    }
    private struct LayoutSnapshot: Equatable {
        let ids: [UUID]
        let selected: UUID?
        let layout: TabPageLayout
    }
    private struct VisibleTab: Identifiable {
        let session: Session
        let width: CGFloat
        var id: UUID { session.id }
    }
    private func revealSelection(_ layout: TabPageLayout) {
        guard let selected = pane.sessions.firstIndex(where: { $0.id == pane.selected }),
              let anchor = pane.sessions.firstIndex(where: { $0.id == pageAnchor }) else { pageAnchor = nil; return }
        let page = layout.page(startingAt: anchor)
        if !layout.pages.indices.contains(page) || !layout.pages[page].contains(where: { $0.index == selected }) { pageAnchor = nil }
    }
    private func showPage(_ index: Int, layout: TabPageLayout) {
        guard layout.pages.indices.contains(index), let first = layout.pages[index].first,
              pane.sessions.indices.contains(first.index) else { return }
        pageAnchor = pane.sessions[first.index].id
    }
    @MainActor private func openMenu() {
        guard LocalVault.shared.unlocked else { return }
        let epoch = LocalVault.shared.epoch
        let titles = TabPageLayout.menuTitles(pane.sessions.map(\.title))
        menuAnchor.show(zip(pane.sessions, titles).map { session, title in
            FormMenuAnchor.Entry(title: title, selected: pane.selected == session.id,
                                 action: {
                                    guard LocalVault.shared.unlocked, LocalVault.shared.epoch == epoch else { return }
                                    state.select(session, in: pane.id)
                                 },
                                 glyph: session.isSerial ? .serial : session.isSFTP ? .folder : .terminal)
        }, extra: nil)
    }
}

/// One cache per pane; no published updates during SwiftUI measurement.
private final class TabTitleMeasurements: ObservableObject {
    private let regular = NSFont.systemFont(ofSize: 12, weight: .regular)
    private let medium = NSFont.systemFont(ofSize: 12, weight: .medium)
    private var cache: [String: CGFloat] = [:]
    private var previous: [String] = []
    private var measured: [CGFloat] = []
    func widths(for titles: [String]) -> [CGFloat] {
        if previous == titles { return measured }
        let wanted = Set(titles)
        cache = cache.filter { wanted.contains($0.key) }
        measured = titles.map { title in
            if let width = cache[title] { return width }
            let text = title as NSString
            let width = TabPageLayout.tabChromeWidth + ceil(max(text.size(withAttributes: [.font: regular]).width,
                text.size(withAttributes: [.font: medium]).width)) + 2
            cache[title] = width
            return width
        }
        previous = titles
        return measured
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
        private var lastDiscretePage: TimeInterval = -.infinity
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
            monitor = nil; accumulated = 0; paged = false; tracking = false; lastDiscretePage = -.infinity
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
            guard event.momentumPhase.isEmpty else { return abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) ? nil : event }
            let dx = event.scrollingDeltaX
            guard abs(dx) > abs(event.scrollingDeltaY), dx != 0 else { return event }
            if event.phase.isEmpty {
                if event.timestamp - lastDiscretePage >= 0.18 {
                    lastDiscretePage = event.timestamp; page?(dx < 0)
                }
                return nil
            }
            tracking = true
            if !paged {
                accumulated += dx
                if abs(accumulated) >= 32 { page?(accumulated < 0); paged = true }
            }
            return nil
        }
    }
}
