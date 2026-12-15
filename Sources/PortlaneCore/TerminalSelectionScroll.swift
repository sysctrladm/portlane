import Foundation

/// Local selection edge geometry, independent of the terminal's mouse mode.
public enum TerminalSelectionScroll {
    public enum Direction: Equatable { case up, down }

    /// Bounded 40 Hz cadence while selecting outside the viewport.
    public static let tickInterval: TimeInterval = 0.025

    public static func linesPerSecond(distance: CGFloat) -> Double {
        guard distance.isFinite else { return 20 }
        return min(160, 20 + 0.8 * Double(max(0, distance)))
    }

    public static func distance(at point: CGPoint, in bounds: CGRect) -> CGFloat {
        max(0, bounds.minY - point.y, point.y - bounds.maxY)
    }

    /// Carry fractional lines between ticks, without catch-up bursts.
    public struct Pacer {
        private var previousDirection: Direction?
        private var remainder = 0.0
        public init() {}
        public mutating func reset() {
            previousDirection = nil
            remainder = 0
        }
        public mutating func lines(direction: Direction, distance: CGFloat) -> Int {
            if previousDirection != direction {
                reset()
                previousDirection = direction
            }
            let credit = remainder + TerminalSelectionScroll.linesPerSecond(distance: distance) * TerminalSelectionScroll.tickInterval
            let whole = Int(credit.rounded(.down))
            remainder = credit - Double(whole)
            return whole
        }
    }

    public static func direction(at point: CGPoint, in bounds: CGRect, flipped: Bool) -> Direction? {
        guard bounds.width > 1, bounds.height > 1, point.y.isFinite,
              bounds.minY.isFinite, bounds.maxY.isFinite else { return nil }
        if point.y < bounds.minY { return flipped ? .up : .down }
        if point.y >= bounds.maxY { return flipped ? .down : .up }
        return nil
    }
    public static func clamped(_ point: CGPoint, in bounds: CGRect) -> CGPoint {
        CGPoint(x: min(max(point.x, bounds.minX), max(bounds.minX, bounds.maxX - 1)),
                y: min(max(point.y, bounds.minY), max(bounds.minY, bounds.maxY - 1)))
    }
}
