import Foundation

/// Keeps the three toolbar actions visible without reducing the filter
/// to an unusably narrow field. Widths are points, not physical pixels.
public enum WorkspaceToolbarLayout {
    public static let headerHeight: Double = 32
    // Three 28 pt actions, 16 pt field padding, at least 110 pt usable field.
    // Retain a small layout allowance to avoid clipping on native displays.
    public static let minimumCompactWidth: Double = 214

    public static func usesCompactRow(sidebarWidth: Double) -> Bool {
        sidebarWidth.isFinite && sidebarWidth >= minimumCompactWidth
    }
}
