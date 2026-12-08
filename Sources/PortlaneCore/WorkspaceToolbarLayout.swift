import Foundation

/// Keeps the three toolbar actions visible without reducing the filter
/// to an unusably narrow field. Widths are points, not physical pixels.
public enum WorkspaceToolbarLayout {
    // 30 + 28 + 30 pt actions, 16 pt field padding, 110 pt usable field.
    public static let minimumCompactWidth: Double = 214

    public static func usesCompactRow(sidebarWidth: Double) -> Bool {
        sidebarWidth.isFinite && sidebarWidth >= minimumCompactWidth
    }
}
