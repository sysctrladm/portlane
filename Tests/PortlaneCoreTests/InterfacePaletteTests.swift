import XCTest
@testable import PortlaneCore

final class InterfacePaletteTests: XCTestCase {
    func testDefaultLightAndSavedDarkPreference() throws {
        let suite = "portlane-theme-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName:suite))
        defer { defaults.removePersistentDomain(forName:suite) }
        XCTAssertTrue(InterfaceThemePreference.isLight(defaults:defaults))
        defaults.set(false,forKey:InterfaceThemePreference.key)
        XCTAssertFalse(InterfaceThemePreference.isLight(defaults:defaults))
        defaults.set(true,forKey:InterfaceThemePreference.key)
        XCTAssertTrue(InterfaceThemePreference.isLight(defaults:defaults))
        defaults.removeObject(forKey:InterfaceThemePreference.key)
        XCTAssertTrue(InterfaceThemePreference.isLight(defaults:defaults))
    }

    func testExistingWorkspaceChromeValuesArePreserved() {
        let light = InterfacePalette(light: true), dark = InterfacePalette(light: false)
        XCTAssertEqual(light.panel, 0.94)
        XCTAssertEqual(dark.panel, 0.086)
        XCTAssertEqual(light.workspace, 0.98)
        XCTAssertEqual(dark.workspace, 0.067)
        XCTAssertEqual(light.border, 0.83)
        XCTAssertEqual(dark.border, 0.18)
    }
    func testFieldsHaveOpaqueThemeSpecificFill() {
        let light = InterfacePalette(light: true), dark = InterfacePalette(light: false)
        XCTAssertEqual(light.fieldFill, 1)
        XCTAssertEqual(dark.fieldFill, dark.panel + (1 - dark.panel) * 0.055, accuracy: 1e-10)
        XCTAssertGreaterThan(dark.fieldFill, dark.panel)
        XCTAssertLessThan(dark.fieldFill, 0.2)
    }
    func testTextContrastOnDialogAndFieldSurfaces() {
        func linear(_ x: Double) -> Double { x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
        func contrast(_ a: Double, _ b: Double) -> Double {
            (max(linear(a), linear(b)) + 0.05) / (min(linear(a), linear(b)) + 0.05)
        }
        for light in [true, false] {
            let p = InterfacePalette(light: light)
            XCTAssertGreaterThanOrEqual(contrast(p.text, p.panel), 4.5)
            XCTAssertGreaterThanOrEqual(contrast(p.muted, p.panel), 4.5)
            XCTAssertGreaterThanOrEqual(contrast(p.text, p.fieldFill), 4.5)
        }
    }
    func testNeutralControlTokensAreSharedAcrossThemes() {
        XCTAssertEqual(InterfacePalette(light: true).neutralInk, 0)
        XCTAssertEqual(InterfacePalette(light: false).neutralInk, 1)
        XCTAssertEqual(InterfacePalette.buttonFillOpacity, 0.065)
        XCTAssertEqual(InterfacePalette.buttonBorderOpacity, 0.13)
        XCTAssertEqual(InterfacePalette.fieldBorderOpacity, 0.18)
    }
    func testDisabledUnlockLabelContrastForEveryAccent() {
        let accents: [UInt32] = [0x54DFBB, 0x34C759, 0x64A8F5, 0xB4A0E5, 0xE5B567, 0xC0C0C0]
        func linear(_ x: Double) -> Double { x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
        for light in [true, false] {
            let p = InterfacePalette(light: light)
            for rgb in accents {
                let c = [16, 8, 0].map { linear((Double((rgb >> $0) & 255) / 255 + p.panel) / 2) }
                let l = 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
                let ink = p.disabledUnlockInk(accentRGB: rgb)
                let ratio = (max(ink, l) + 0.05) / (min(ink, l) + 0.05)
                XCTAssertGreaterThanOrEqual(ratio, 4.5)
            }
        }
    }
}
