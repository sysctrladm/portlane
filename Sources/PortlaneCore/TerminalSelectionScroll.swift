import Foundation

/// Local selection edge geometry, independent of the terminal's mouse mode.
public enum TerminalSelectionScroll {
    public enum Direction: Equatable { case up, down }
    public static func direction(at point: CGPoint, in bounds: CGRect, flipped: Bool) -> Direction? {
        guard bounds.width > 1, bounds.height > 1 else { return nil }
        if point.y < bounds.minY { return flipped ? .up : .down }
        if point.y >= bounds.maxY { return flipped ? .down : .up }
        return nil
    }
    public static func clamped(_ point: CGPoint, in bounds: CGRect) -> CGPoint {
        CGPoint(x: min(max(point.x, bounds.minX), max(bounds.minX, bounds.maxX - 1)),
                y: min(max(point.y, bounds.minY), max(bounds.minY, bounds.maxY - 1)))
    }
}
