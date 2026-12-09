import XCTest
@testable import PortlaneCore

final class ConfirmationPreferencesTests: XCTestCase {
    func testIndependentPreferencesAndQuitRisk() throws {
        let suite = "portlane.confirmations.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let active = WorkspaceExitRisk([.init(phase: .connected, transferring: true)])
        let idle = WorkspaceExitRisk([])
        XCTAssertTrue(ConfirmationPreferences.confirmsQuit(defaults: defaults))
        XCTAssertTrue(ConfirmationPreferences.confirmsClose(defaults: defaults))
        XCTAssertTrue(ConfirmationPreferences.requiresQuitConfirmation(risk: active, defaults: defaults))
        XCTAssertFalse(ConfirmationPreferences.requiresQuitConfirmation(risk: idle, defaults: defaults))
        XCTAssertFalse(ConfirmationPreferences.requiresQuitConfirmation(risk: nil, defaults: defaults))
        defaults.set(false, forKey: ConfirmationPreferences.quitKey)
        let reopened = try XCTUnwrap(UserDefaults(suiteName: suite))
        XCTAssertFalse(ConfirmationPreferences.requiresQuitConfirmation(risk: active, defaults: reopened))
        XCTAssertTrue(ConfirmationPreferences.confirmsClose(defaults: reopened))
        defaults.set(true, forKey: ConfirmationPreferences.quitKey)
        defaults.set(false, forKey: ConfirmationPreferences.closeKey)
        XCTAssertTrue(ConfirmationPreferences.requiresQuitConfirmation(risk: active, defaults: defaults))
        XCTAssertFalse(ConfirmationPreferences.confirmsClose(defaults: defaults))
        var gate = ExitConfirmationGate()
        XCTAssertEqual(gate.request(requiresConfirmation: false, modalAvailable: false), .deny)
        XCTAssertEqual(gate.request(requiresConfirmation: false, modalAvailable: true), .allow)
    }
    func testResetBackupRestoreAndLegacyDefaults() throws {
        let suite = "portlane.confirmations.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: dir) }
        defaults.set(false, forKey: ConfirmationPreferences.quitKey)
        defaults.set(true, forKey: ConfirmationPreferences.closeKey)
        let backup = try ConfigurationReset.perform(defaults: defaults, directory: dir)
        XCTAssertTrue(ConfirmationPreferences.confirmsQuit(defaults: defaults))
        XCTAssertTrue(ConfirmationPreferences.confirmsClose(defaults: defaults))
        _ = try ConfigurationReset.restore(ConfigurationReset.read(backup), defaults: defaults, directory: dir)
        XCTAssertFalse(ConfirmationPreferences.confirmsQuit(defaults: defaults))
        XCTAssertTrue(ConfirmationPreferences.confirmsClose(defaults: defaults))
        func encoded(_ values: [String: Any]) throws -> Data {
            try PropertyListSerialization.data(fromPropertyList: ["formatVersion": 1, "createdAt": Date(), "preferences": values], format: .xml, options: 0)
        }
        for key in [ConfirmationPreferences.quitKey, ConfirmationPreferences.closeKey] {
            XCTAssertThrowsError(try ConfigurationReset.decode(encoded([key: 1])))
            XCTAssertThrowsError(try ConfigurationReset.decode(encoded([key: "false"])))
        }
        _ = try ConfigurationReset.restore(ConfigurationReset.decode(encoded([:])), defaults: defaults, directory: dir)
        XCTAssertTrue(ConfirmationPreferences.confirmsQuit(defaults: defaults))
        XCTAssertTrue(ConfirmationPreferences.confirmsClose(defaults: defaults))
    }
}
