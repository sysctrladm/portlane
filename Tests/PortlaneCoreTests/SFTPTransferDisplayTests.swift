import XCTest
@testable import PortlaneCore

final class SFTPTransferDisplayTests: XCTestCase {
    func testDefaultAndInvalidPreferenceUseFloatingCard() {
        XCTAssertEqual(SFTPTransferDisplay(stored: nil), .floatingCard)
        XCTAssertEqual(SFTPTransferDisplay(stored: "invalid"), .floatingCard)
        XCTAssertEqual(SFTPTransferDisplay.defaultMode, .floatingCard)
        for mode in SFTPTransferDisplay.allCases {
            XCTAssertEqual(SFTPTransferDisplay(stored: mode.rawValue), mode)
        }
    }

    func testOnlyBottomBarReservesFileListSpace() {
        let bar = SFTPTransferDisplay.bottomBar
        XCTAssertEqual(bar.reservedHeight(transferring: false, hasNotice: false), 0)
        XCTAssertEqual(bar.reservedHeight(transferring: true, hasNotice: false), SFTPTransferDisplay.progressHeight)
        XCTAssertEqual(bar.reservedHeight(transferring: false, hasNotice: true), ScriptsPanelLayout.headerHeight)
        XCTAssertEqual(bar.reservedHeight(transferring: true, hasNotice: true), SFTPTransferDisplay.progressHeight)
        for transferring in [false, true] {
            for hasNotice in [false, true] {
                XCTAssertEqual(SFTPTransferDisplay.floatingCard.reservedHeight(transferring: transferring, hasNotice: hasNotice), 0)
            }
        }
    }

    func testPreferencePersistsAndRestoresThroughConfigurationBackup() throws {
        let suite = "portlane-transfer-display-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: dir) }
        let key = SFTPTransferDisplay.storageKey
        defaults.set(SFTPTransferDisplay.bottomBar.rawValue, forKey: key)
        let reopened = try XCTUnwrap(UserDefaults(suiteName: suite))
        XCTAssertEqual(SFTPTransferDisplay(stored: reopened.string(forKey: key)), .bottomBar)
        let backup = try ConfigurationReset.perform(defaults: defaults, directory: dir)
        XCTAssertEqual(SFTPTransferDisplay(stored: defaults.string(forKey: key)), .floatingCard)
        _ = try ConfigurationReset.restore(ConfigurationReset.read(backup), defaults: defaults, directory: dir)
        XCTAssertEqual(SFTPTransferDisplay(stored: defaults.string(forKey: key)), .bottomBar)
    }

    func testOldBackupDefaultsToFloatingAndRejectsInvalidDisplay() throws {
        func encoded(_ values: [String: Any]) throws -> Data {
            try PropertyListSerialization.data(fromPropertyList: ["formatVersion": 1, "createdAt": Date(), "preferences": values], format: .xml, options: 0)
        }
        let suite = "portlane-transfer-display-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: dir) }
        let key = SFTPTransferDisplay.storageKey
        defaults.set(SFTPTransferDisplay.bottomBar.rawValue, forKey: key)
        _ = try ConfigurationReset.restore(ConfigurationReset.decode(encoded(["sftpMaxDownloadGiB": 100])), defaults: defaults, directory: dir)
        XCTAssertEqual(SFTPTransferDisplay(stored: defaults.string(forKey: key)), .floatingCard)
        XCTAssertThrowsError(try ConfigurationReset.decode(encoded([key: "unknown"])))
        XCTAssertThrowsError(try ConfigurationReset.decode(encoded([key: true])))
    }
}
