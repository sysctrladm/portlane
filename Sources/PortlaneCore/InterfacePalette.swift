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
    public static let fieldBorderOpacity = 0.18
    public static let buttonFillOpacity = 0.065
    public static let buttonBorderOpacity = 0.13
}
