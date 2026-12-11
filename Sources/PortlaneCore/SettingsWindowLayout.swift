import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Settings uses a single fixed content size. Position the complete native
/// window relative to its owning workspace. The header and footer are
/// part of the fixed content size.
public enum SettingsWindowLayout {
    public static let contentSize = CGSize(width: 780, height: 550)
    public static let headerHeight: CGFloat = 48
    public static let footerHeight: CGFloat = 54
    public static let navigationRowHeight: CGFloat = 31
    public static let navigationRowGap: CGFloat = 3
    // Align navigation icons with the window header.
    public static let navigationInset: CGFloat = WorkspaceToolbarLayout.popupInset - WorkspaceToolbarLayout.contentInset

    public static func origin(for size: CGSize, over workspace: CGRect,
                              visibleFrame: CGRect? = nil) -> CGPoint {
        let centered = CGPoint(x: workspace.midX - size.width / 2,
                               y: workspace.midY - size.height / 2)
        guard let visible = visibleFrame, !visible.isEmpty else { return centered }
        // Preserve the center whenever possible. Near a screen edge keep the
        // fixed-size window reachable, without resizing it.
        return CGPoint(x: max(visible.minX, min(centered.x, visible.maxX - size.width)),
                       y: max(visible.minY, min(centered.y, visible.maxY - size.height)))
    }
}
