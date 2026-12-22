import Foundation

/// Keeps the three toolbar actions visible without reducing the filter
/// to an unusably narrow field. Widths are points, not physical pixels.
public enum WorkspaceToolbarLayout {
    public static let headerHeight: Double = 32
    public static let contentInset: CGFloat = 12
    public static let toolbarInset: CGFloat = 8
    public static let actionGap: CGFloat = 4
    public static let labelGap: CGFloat = InterfaceGlyph.labelSpacing
    public static let dividerGap: CGFloat = 8
    public static let rowHeight: CGFloat = 28
    public static let footerHeight: CGFloat = 28
    // The separator occupies the existing action gap, not an extra control slot.
    public static let footerActionDividerSlot: CGFloat = actionGap
    public static let footerStatusGap: CGFloat = 8
    // Match the trailing dot edge to the leading action canvas edge without
    // putting a passive status dot in a button-sized frame.
    public static let footerStatusOpticalInset: CGFloat = InterfaceGlyph.controlInset
    public static let nestingIndent: CGFloat = 16
    public static let fileRowHeight: CGFloat = 27
    public static let fileColumnHeaderHeight: CGFloat = 24
    public static let fileSizeColumnWidth: CGFloat = 70
    public static let fileModifiedColumnWidth: CGFloat = 76
    public static let floatingInset: CGFloat = 10
    public static func floatingTrailingInset(scrollbarWidth: CGFloat) -> CGFloat {
        scrollbarWidth.isFinite && scrollbarWidth > 0 ? scrollbarWidth + 6 : floatingInset
    }
    public static let popupInset: CGFloat = 22

    public static func treeLeadingInset(depth: Int) -> CGFloat {
        contentInset + CGFloat(max(0, depth)) * nestingIndent
    }

    // Preserve 110 pt of usable filter width after the new gaps and edge inset.
    // A four-point allowance avoids clipping on native displays.
    public static let minimumCompactWidth: Double = Double(contentInset + actionGap + 110 +
        3 * InterfaceGlyph.toolbarHitWidth + 2 * actionGap + toolbarInset + 4)

    public static func usesCompactRow(sidebarWidth: Double) -> Bool {
        sidebarWidth.isFinite && sidebarWidth >= minimumCompactWidth
    }
}
