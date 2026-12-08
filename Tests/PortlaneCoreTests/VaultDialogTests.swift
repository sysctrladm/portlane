import Foundation
import XCTest
@testable import PortlaneCore

final class VaultDialogTests: XCTestCase {
    func testShortPasswordTakesPriorityOverMismatch() {
        let expected = "Master Password must contain at least 12 characters."
        XCTAssertEqual(VaultPasswordPolicy.confirmationError("short", "different"), expected)
        XCTAssertEqual(VaultPasswordPolicy.confirmationError("short", "short"), expected)
    }
    func testValidLengthAndMismatch() {
        XCTAssertNil(VaultPasswordPolicy.confirmationError("123456789012", "123456789012"))
        XCTAssertEqual(VaultPasswordPolicy.confirmationError("123456789012", "123456789013"), "Master Passwords do not match.")
    }
    func testExactUTF8AndBounds() {
        XCTAssertNotNil(VaultPasswordPolicy.confirmationError("password1234é", "password1234e\u{301}"))
        XCTAssertNotNil(VaultPasswordPolicy.validationError(String(repeating: "x", count: 4097)))
        XCTAssertNotNil(VaultPasswordPolicy.validationError("password1234\0"))
    }
    private func directory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }
    func testRemoveVaultAndAutomaticBackupsOnly() throws {
        let dir = try directory()
        let removed = ["credentials.vault", "credentials.previous.vault", "credentials.before-restore.vault"]
        let retained = [".lock", "export.vault", "hosts.json"]
        for name in removed + retained { try Data([1]).write(to: dir.appendingPathComponent(name)) }
        try VaultRemoval.removeFiles(in: dir, authorize: {})
        for name in removed { XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent(name).path)) }
        for name in retained { XCTAssertEqual(try Data(contentsOf: dir.appendingPathComponent(name)), Data([1])) }
    }
    func testFailedAuthorizationPreservesEveryVaultFile() throws {
        let dir = try directory()
        let names = ["credentials.vault", "credentials.previous.vault", "credentials.before-restore.vault"]
        for name in names { try Data([1]).write(to: dir.appendingPathComponent(name)) }
        XCTAssertThrowsError(try VaultRemoval.removeFiles(in: dir) { throw HostError.invalid("Incorrect Master Password") })
        for name in names { XCTAssertEqual(try Data(contentsOf: dir.appendingPathComponent(name)), Data([1])) }
    }
    func testMissingBackupsAreAllowed() throws {
        let dir = try directory(), primary = dir.appendingPathComponent("credentials.vault")
        try Data([1]).write(to: primary)
        try VaultRemoval.removeFiles(in: dir, authorize: {})
        XCTAssertFalse(FileManager.default.fileExists(atPath: primary.path))
    }
    func testBackupFailurePreservesActiveVault() throws {
        let dir = try directory(), primary = dir.appendingPathComponent("credentials.vault")
        try Data([1]).write(to: primary)
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("credentials.previous.vault"), withIntermediateDirectories: false)
        XCTAssertThrowsError(try VaultRemoval.removeFiles(in: dir, authorize: {}))
        XCTAssertEqual(try Data(contentsOf: primary), Data([1]))
    }
    func testBackupSymlinkNeverDeletesTarget() throws {
        let dir = try directory(), target = dir.appendingPathComponent("external.vault")
        try Data([7]).write(to: target)
        try Data([1]).write(to: dir.appendingPathComponent("credentials.vault"))
        try FileManager.default.createSymbolicLink(at: dir.appendingPathComponent("credentials.previous.vault"), withDestinationURL: target)
        try VaultRemoval.removeFiles(in: dir, authorize: {})
        XCTAssertEqual(try Data(contentsOf: target), Data([7]))
    }
}
