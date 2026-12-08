/// Log surfaces follow application appearance, not the terminal's ANSI theme.
public struct DiagnosticConsolePalette: Equatable {
    public let light: Bool
    public init(light: Bool) { self.light = light }
    public var background: String { light ? "F8F8F8" : "191919" }
    public var foreground: String { light ? "262626" : "E0E0E0" }
    public var muted: String { light ? "666666" : "A2A8B0" }
    public func severity(_ level: LogLevel) -> String {
        switch level {
        case .error: return light ? "B42332" : "E06C75"
        case .warning: return light ? "86570B" : "E5B567"
        case .info: return light ? "18765E" : "83C6AC"
        case .debug: return light ? "3266B2" : "8EAEF5"
        case .trace: return light ? "7652A5" : "B4A0E5"
        }
    }
}
