import XCTest
@testable import PortlaneCore

final class CredentialMigrationTests: XCTestCase {
    private let failure = HostError.invalid("Simulated Keychain failure")
    func testCurrentCredentialTakesPrecedence() throws {
        let value = try CredentialMigration.read(current: { "new" }, legacy: { XCTFail("Must not read legacy"); return "old" }, create: { _ in XCTFail() }, removeLegacy: { XCTFail() }, migrationFailed: { _ in XCTFail() })
        XCTAssertEqual(value, "new")
    }
    func testMigrationVerifiesBeforeRemovingLegacy() throws {
        var current: String?; var events: [String] = []
        let value = try CredentialMigration.read(current: { events.append("read"); return current }, legacy: { events.append("legacy"); return "old" }, create: { events.append("create"); current = $0 }, removeLegacy: { events.append("remove") }, migrationFailed: { _ in XCTFail() })
        XCTAssertEqual(value, "old")
        XCTAssertEqual(events, ["read", "legacy", "create", "read", "remove"])
    }
    func testFailedCreatePreservesLegacy() throws {
        var failures = 0
        let value = try CredentialMigration.read(current: { nil }, legacy: { "old" }, create: { _ in throw self.failure }, removeLegacy: { XCTFail() }, migrationFailed: { _ in failures += 1 })
        XCTAssertEqual(value, "old"); XCTAssertEqual(failures, 1)
    }
    func testFailedVerificationPreservesLegacy() throws {
        var failures = 0
        let value = try CredentialMigration.read(current: { nil }, legacy: { "old" }, create: { _ in }, removeLegacy: { XCTFail() }, migrationFailed: { _ in failures += 1 })
        XCTAssertEqual(value, "old"); XCTAssertEqual(failures, 1)
    }
    func testDeniedCurrentReadDoesNotFallBack() {
        XCTAssertThrowsError(try CredentialMigration.read(current: { throw self.failure }, legacy: { XCTFail(); return nil }, create: { _ in XCTFail() }, removeLegacy: { XCTFail() }, migrationFailed: { _ in XCTFail() }))
    }
    func testMissingBothDoesNotWrite() throws {
        XCTAssertNil(try CredentialMigration.read(current: { nil }, legacy: { nil }, create: { _ in XCTFail() }, removeLegacy: { XCTFail() }, migrationFailed: { _ in XCTFail() }))
    }
    func testLegacyRemovalFailurePreservesUsableValue() throws {
        var current: String?; var failures = 0
        let value = try CredentialMigration.read(current: { current }, legacy: { "old" }, create: { current = $0 }, removeLegacy: { throw self.failure }, migrationFailed: { _ in failures += 1 })
        XCTAssertEqual(value, "old"); XCTAssertEqual(current, "old"); XCTAssertEqual(failures, 1)
    }
    func testFolderDeletionCanRetainCredentialsWhileClosingSessions() throws {
        let host = Host(name: "Test", address: "example.com", username: "admin", folder: "Lab")
        let plan = try FolderDeletionPlan(path: "Lab", mode: .deleteContents, from: Workspace(hosts: [host], folders: ["Lab"]))
        var disconnected: Set<UUID> = []
        let failures = try plan.apply(deleteCredentials: false, persist: { XCTAssertTrue($0.hosts.isEmpty) }, disconnect: { disconnected = $0 }, removeCredential: { _ in XCTFail("Must keep credentials") })
        XCTAssertTrue(failures.isEmpty); XCTAssertEqual(disconnected, [host.id])
    }
}
