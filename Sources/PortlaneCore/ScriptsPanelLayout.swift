import Foundation

/// Proportional vertical split. Only the user's expanded fraction is persisted;
/// temporary collapse and window resizing never replace that preference.
public enum ScriptsPanelLayout {
    public static let defaultFraction = 1.0 / 3.0
    public static let minimumFraction = 0.20
    public static let maximumFraction = 0.50
    /// Shared height for the Scripts and Command Composer bottom headers.
    public static let headerHeight = 34.0
    public static let dividerHeight = 7.0

    public static func normalizedFraction(_ fraction: Double) -> Double {
        guard fraction.isFinite else { return defaultFraction }
        return min(maximumFraction, max(minimumFraction, fraction))
    }

    public static func panelHeight(totalHeight: Double, fraction: Double, expanded: Bool) -> Double {
        guard totalHeight.isFinite, totalHeight > 0 else { return 0 }
        guard expanded else { return min(headerHeight, totalHeight) }
        return min(totalHeight, max(headerHeight + dividerHeight, totalHeight * normalizedFraction(fraction)))
    }

    /// Moving the divider up increases the bottom panel's height. Global drag
    /// translation is measured from the initial divider location, not each redraw.
    public static func resizedFraction(totalHeight: Double, fraction: Double, translation: Double) -> Double {
        let initial = normalizedFraction(fraction)
        guard totalHeight.isFinite, totalHeight > headerHeight + dividerHeight,
              translation.isFinite, translation != 0 else { return initial }
        let start = panelHeight(totalHeight: totalHeight, fraction: initial, expanded: true)
        return normalizedFraction((start - translation) / totalHeight)
    }
}
