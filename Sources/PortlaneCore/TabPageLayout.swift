import Foundation

/// Contiguous windows of complete tabs. The final window can overlap the
/// previous one to use the available width rather than showing a lonely tab.
public struct TabPageLayout: Equatable {
    public struct Item: Equatable {
        public let index: Int
        public let width: CGFloat
    }
    public let pages: [[Item]]
    public let showsMenu: Bool
    public let showsArrows: Bool
    public static let minimumTabWidth: CGFloat = 88
    public static let maximumOverflowTabWidth: CGFloat = 240
    public static let controlWidth = InterfaceGlyph.toolbarHitWidth
    public static let tabChromeWidth = WorkspaceToolbarLayout.contentInset + InterfaceGlyph.actionCanvas + 2 * WorkspaceToolbarLayout.labelGap + InterfaceGlyph.toolbarHitWidth + WorkspaceToolbarLayout.actionGap

    public init(width: CGFloat, naturalWidths: [CGFloat]) {
        let available = width.isFinite ? max(0, floor(width)) : 0
        let natural = naturalWidths.map { $0.isFinite ? max(Self.minimumTabWidth, ceil($0)) : Self.minimumTabWidth }
        guard !natural.isEmpty else { pages = []; showsMenu = false; showsArrows = false; return }
        // Never shorten a title if all natural widths fit. For overflow only,
        // bound unusually long titles so they cannot monopolize a wide pane.
        let widths = natural.reduce(0, +) <= available ? natural : natural.map { min($0, Self.maximumOverflowTabWidth) }
        if available >= Self.minimumTabWidth && (widths.count == 1 || widths.reduce(0, +) <= available) {
            pages = [widths.enumerated().map { Item(index: $0.offset, width: min($0.element, available)) }]
            showsMenu = false; showsArrows = false; return
        }
        let menu = available >= Self.controlWidth
        let arrows = widths.count > 1 && available >= Self.minimumTabWidth + 3 * Self.controlWidth
        let capacity = available - (arrows ? 3 * Self.controlWidth : menu ? Self.controlWidth : 0)
        guard capacity >= Self.minimumTabWidth else { pages = []; showsMenu = menu; showsArrows = false; return }
        // Bound an exceptionally long title so two complete tabs can fit
        // when space permits. Spend any residual space on another whole tab,
        // truncating its title instead of clipping the close control.
        let limit = widths.count > 1 && capacity >= 2 * Self.minimumTabWidth
            ? capacity - Self.minimumTabWidth : capacity
        let items = widths.enumerated().map { Item(index: $0.offset, width: min($0.element, limit)) }
        var result: [[Item]] = []; var current: [Item] = []; var used: CGFloat = 0
        for item in items {
            if !current.isEmpty && capacity - used < Self.minimumTabWidth {
                result.append(current); current = []; used = 0
            }
            let fitted = Item(index: item.index, width: min(item.width, capacity - used))
            current.append(fitted); used += fitted.width
        }
        // Backfill the final page with preceding tabs, even when the preceding
        // title needs truncating. The new page must reveal at least one new tab.
        if let previous = result.last, let first = current.first {
            var start = first.index
            while start > (previous.first?.index ?? 0) + 1, capacity - used >= Self.minimumTabWidth {
                start -= 1
                let fitted = Item(index: start, width: min(items[start].width, capacity - used))
                current.insert(fitted, at: 0); used += fitted.width
            }
        }
        if !current.isEmpty { result.append(current) }
        if result.count == 1 {
            // All tabs are visible: give the control slots back to titles.
            var expanded = result[0]
            var spare = available - expanded.reduce(0) { $0 + $1.width }
            for i in expanded.indices {
                let extra = min(spare, max(0, natural[expanded[i].index] - expanded[i].width))
                expanded[i] = Item(index: expanded[i].index, width: expanded[i].width + extra)
                spare -= extra
            }
            pages = [expanded]; showsMenu = false; showsArrows = false
        } else {
            pages = result; showsMenu = menu; showsArrows = arrows
        }
    }

    /// Preserve an existing page if it already shows the selected session.
    /// Otherwise prefer the window with the greatest number of whole tabs.
    public func page(containing index: Int?, preferred: Int? = nil) -> Int {
        guard let index else { return 0 }
        if let preferred, pages.indices.contains(preferred), pages[preferred].contains(where: { $0.index == index }) { return preferred }
        let matches = pages.indices.filter { page in pages[page].contains { $0.index == index } }
        return matches.max { a, b in pages[a].count < pages[b].count } ?? 0
    }
    /// A manual page anchor is a session ID resolved to its current index.
    /// Exact starts are checked first because the final windows may overlap.
    public func page(startingAt index: Int) -> Int {
        pages.firstIndex { $0.first?.index == index } ?? page(containing: index)
    }

    public static func survivingAnchor(_ anchor: UUID?, old: [UUID], new: [UUID]) -> UUID? {
        guard let anchor else { return nil }
        let remaining = Set(new)
        if remaining.contains(anchor) { return anchor }
        guard let index = old.firstIndex(of: anchor) else { return nil }
        return old.dropFirst(index + 1).first(where: remaining.contains)
            ?? old.prefix(index).reversed().first(where: remaining.contains)
    }

    /// Suffix only duplicate titles, using their existing tab order.
    public static func menuTitles(_ titles: [String]) -> [String] {
        let counts = Dictionary(grouping: titles, by: { $0 }).mapValues(\.count)
        var seen: [String: Int] = [:]
        var used = Set(titles)
        return titles.map { title in
            guard (counts[title] ?? 0) > 1 else { return title }
            var label: String
            repeat {
                seen[title, default: 0] += 1
                label = "\(title) (\(seen[title, default: 0]))"
            } while used.contains(label)
            used.insert(label)
            return label
        }
    }
}
