import Foundation

/// The application chrome is independent of terminal ANSI colors and the OS theme.
/// Both the SwiftUI and AppKit renderers consume these same sRGB values.
public struct InterfacePalette: Equatable {
    public let light: Bool
    public init(light: Bool) { self.light = light }
    public var panel: Double { light ? 0.94 : 0.086 }
    public var workspace: Double { light ? 0.98 : 0.067 }
    public var border: Double { light ? 0.83 : 0.18 }
    public var text: Double { light ? 0.16 : 0.84 }
    public var muted: Double { light ? 0.38 : 0.54 }
    public var selection: Double { light ? 0.88 : 0.14 }
    public var neutralInk: Double { light ? 0 : 1 }
    public var fieldFill: Double { light ? 1 : panel + (1 - panel) * 0.055 }
    /// The disabled unlock background retains its existing 50% accent fade.
    /// Choose an undimmed label with maximum contrast against that surface.
    public func disabledUnlockInk(accentRGB: UInt32) -> Double {
        let channels = [16, 8, 0].map { shift in
            (Double((accentRGB >> shift) & 255) / 255 + panel) / 2
        }
        func linear(_ x: Double) -> Double {
            x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(channels[0]) + 0.7152 * linear(channels[1]) + 0.0722 * linear(channels[2])
        return (luminance + 0.05) / 0.05 >= 1.05 / (luminance + 0.05) ? 0 : 1
    }
    public static let disabledDarkButtonText = 0.64
    public static let disabledDarkButtonFill = 0.188
    public static let disabledDarkIcon = 0.52
    public static let disabledDarkAccentOpacity = 0.14
    public static let fieldBorderOpacity = 0.18
    public static let buttonFillOpacity = 0.065
    public static let buttonBorderOpacity = 0.13
}

/// The primary (left-hand) appearance option for unset preferences.
public enum InterfaceThemePreference {
    public static let key = "lightTheme"
    public static let defaultLight = true
    public static func isLight(defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: key) as? Bool ?? defaultLight
    }
}
