import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Geometry shared by terminal surfaces. The PTY receives the inset terminal's size,
/// not the outer workspace's size. Tiny panes sacrifice padding before content.
public enum TerminalViewport {
    public static let defaultHorizontal = 10.0
    public static let defaultVertical = 10.0
    /// Scrollbar spans the entire pane, independent of the text insets.
    public static func scrollbar(in bounds: CGRect, width: CGFloat) -> CGRect {
        let w = min(max(0, width), max(0, bounds.width))
        return CGRect(x: bounds.maxX - w, y: bounds.minY, width: w, height: max(0, bounds.height))
    }

    /// Center whole rows using the renderer's cell height, retaining the
    /// original row capacity and falling back for invalid or tiny geometries.
    public static func centeredRows(in viewport: CGRect, rowHeight: CGFloat) -> CGRect {
        guard viewport.height.isFinite, viewport.height > 0,
              rowHeight.isFinite, rowHeight >= 1, rowHeight <= viewport.height else { return viewport }
        let rows = (viewport.height / rowHeight).rounded(.down)
        var height = min(viewport.height, rows * rowHeight)
        // Avoid losing a row through floating-point rounding at a boundary.
        if (height / rowHeight).rounded(.down) < rows {
            height = min(viewport.height, height.nextUp)
        }
        return CGRect(x: viewport.minX, y: viewport.minY + (viewport.height - height) / 2,
                      width: viewport.width, height: height)
    }

    public static func content(in bounds: CGRect, horizontal: Double = defaultHorizontal, vertical: Double = defaultVertical) -> CGRect {
        let h = CGFloat(horizontal.isFinite ? min(24, max(0, horizontal)) : defaultHorizontal)
        let v = CGFloat(vertical.isFinite ? min(24, max(0, vertical)) : defaultVertical)
        let dx = min(h, max(0, (bounds.width - 40) / 2))
        let dy = min(v, max(0, (bounds.height - 40) / 2))
        return bounds.insetBy(dx: dx, dy: dy)
    }
}
