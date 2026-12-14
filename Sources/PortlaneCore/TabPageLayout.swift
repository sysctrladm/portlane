import Foundation

/// Pages contain complete tabs; only a tab wider than a whole page is shortened.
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

    public init(width: CGFloat, naturalWidths: [CGFloat]) {
        let available = width.isFinite ? max(0, floor(width)) : 0
        let widths = naturalWidths.map { $0.isFinite ? max(Self.minimumTabWidth, ceil($0)) : Self.minimumTabWidth }
        guard !widths.isEmpty else { pages = []; showsMenu = false; showsArrows = false; return }
        if widths.reduce(0, +) <= available {
            pages = [widths.enumerated().map { Item(index: $0.offset, width: $0.element) }]
            showsMenu = false; showsArrows = false; return
        }
        showsMenu = available >= Self.controlWidth
        showsArrows = widths.count > 1 && available >= Self.minimumTabWidth + 3 * Self.controlWidth
        let capacity = available - (showsArrows ? 3 * Self.controlWidth : showsMenu ? Self.controlWidth : 0)
        guard capacity >= Self.minimumTabWidth else { pages = []; return }
        var result: [[Item]] = []; var current: [Item] = []; var used: CGFloat = 0
        for (index, natural) in widths.enumerated() {
            let itemWidth = min(natural, capacity)
            if !current.isEmpty && used + itemWidth > capacity {
                result.append(current); current = []; used = 0
            }
            current.append(Item(index: index, width: itemWidth)); used += itemWidth
        }
        if !current.isEmpty { result.append(current) }
        pages = result
    }
    public func page(containing index: Int?) -> Int {
        guard let index else { return 0 }
        return pages.firstIndex { $0.contains { $0.index == index } } ?? 0
    }
}
