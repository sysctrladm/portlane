import XCTest
@testable import PortlaneCore

final class DiagnosticConsolePaletteTests: XCTestCase {
    private func luminance(_ hex: String) throws -> Double {
        let n = try XCTUnwrap(UInt32(hex, radix: 16))
        XCTAssertEqual(hex.count, 6)
        func linear(_ value: UInt32) -> Double {
            let c = Double(value) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear((n >> 16) & 255) + 0.7152 * linear((n >> 8) & 255) + 0.0722 * linear(n & 255)
    }
    func testEveryLogTextColorMeetsContrastInBothModes() throws {
        for light in [true, false] {
            let p = DiagnosticConsolePalette(light: light)
            let background = try luminance(p.background)
            for color in [p.foreground, p.muted] + LogLevel.allCases.map(p.severity) {
                let fg = try luminance(color)
                XCTAssertGreaterThanOrEqual((max(fg, background) + 0.05) / (min(fg, background) + 0.05), 4.5, "\(color) on \(p.background)")
            }
        }
    }
    func testAppearanceChangesEverySemanticColor() {
        let light = DiagnosticConsolePalette(light: true), dark = DiagnosticConsolePalette(light: false)
        XCTAssertNotEqual(light.background, dark.background)
        XCTAssertNotEqual(light.foreground, dark.foreground)
        XCTAssertNotEqual(light.muted, dark.muted)
        for severity in LogLevel.allCases { XCTAssertNotEqual(light.severity(severity), dark.severity(severity)) }
        for palette in [light, dark] { XCTAssertEqual(Set(LogLevel.allCases.map(palette.severity)).count, LogLevel.allCases.count) }
    }
}
