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
    public static let controlWidth = InterfaceGlyph.toolbarHitWidth
    public static let tabChromeWidth = WorkspaceToolbarLayout.contentInset + InterfaceGlyph.actionCanvas + 2 * WorkspaceToolbarLayout.labelGap + InterfaceGlyph.toolbarHitWidth + WorkspaceToolbarLayout.actionGap
    // Leave approximately 64 points for a meaningful title, not just an ellipsis.
    // Short titles retain their natural width. Extremely narrow panes may show
    // a single compressed tab; the native menu still exposes every full title.
    public static let readableTabWidth = tabChromeWidth + 64

    public init(width: CGFloat, naturalWidths: [CGFloat]) {
        let available = width.isFinite ? max(0, floor(width)) : 0
        let natural = naturalWidths.map { $0.isFinite ? max(Self.minimumTabWidth, ceil($0)) : Self.minimumTabWidth }
        guard !natural.isEmpty else { pages = []; showsMenu = false; showsArrows = false; return }
        let minimums = natural.map { min($0, Self.readableTabWidth) }
        // First try all tabs without spending space on overflow controls.
        // Compress fairly only if each title can retain its readable minimum.
        if available >= Self.minimumTabWidth && (natural.count == 1 || minimums.reduce(0, +) <= available) {
            pages = [Self.fit(0..<natural.count, natural: natural, capacity: available)]
            showsMenu = false; showsArrows = false; return
        }
        let menu = available >= Self.controlWidth
        let arrows = natural.count > 1 && available >= Self.readableTabWidth + 3 * Self.controlWidth
        let capacity = available - (arrows ? 3 * Self.controlWidth : menu ? Self.controlWidth : 0)
        guard capacity >= Self.minimumTabWidth else { pages = []; showsMenu = menu; showsArrows = false; return }
        // Pack windows by readable minima, not by the order in which titles
        // consume their natural widths. A long title cannot starve its neighbor.
        let floors = minimums.map { min($0, capacity) }
        var ranges: [Range<Int>] = []
        var start = 0
        var used: CGFloat = 0
        for i in natural.indices {
            if i > start && used + floors[i] > capacity {
                ranges.append(start..<i); start = i; used = 0
            }
            used += floors[i]
        }
        // The final window overlaps its predecessor when there is room, but
        // must advance by at least one tab to make navigation meaningful.
        if let previous = ranges.last {
            while start > previous.lowerBound + 1 && used + floors[start - 1] <= capacity {
                start -= 1; used += floors[start]
            }
        }
        ranges.append(start..<natural.count)
        pages = ranges.map { Self.fit($0, natural: natural, capacity: capacity) }
        showsMenu = menu; showsArrows = arrows
    }

    /// Water-fill the available width: short titles remain whole, while long
    /// titles share a common cap. Whole-point widths keep adjacent frames aligned.
    /// Distribute rounding remainder across compressed titles, never as inter-tab gaps.
    private static func fit(_ range: Range<Int>, natural: [CGFloat], capacity: CGFloat) -> [Item] {
        let widths = range.map { natural[$0] }
        guard !widths.isEmpty else { return [] }
        guard widths.reduce(0, +) > capacity else {
            return range.map { Item(index: $0, width: natural[$0]) }
        }
        var remaining = capacity
        var count = widths.count
        var cap = floor(capacity / CGFloat(count))
        for width in widths.sorted() {
            cap = floor(remaining / CGFloat(count))
            if width > cap { break }
            remaining -= width; count -= 1
            if count == 0 { break }
        }
        var remainder = capacity - widths.reduce(CGFloat.zero) { $0 + min($1, cap) }
        return range.map { index in
            var width = min(natural[index], cap)
            if remainder >= 1 && natural[index] > width {
                width += 1; remainder -= 1
            }
            return Item(index: index, width: width)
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
