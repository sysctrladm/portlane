import XCTest
@testable import PortlaneCore

final class FolderDeletionTests: XCTestCase {
    private func host(_ name: String, folder: String) -> PortlaneCore.Host {
        PortlaneCore.Host(name: name, address: "router.example.com", username: "admin", folder: folder)
    }
    private func fixture() -> Workspace {
        var serial = host("Console", folder: "Production/Network/Devices")
        var profile = SerialProfile(); profile.device = "/dev/cu.testserial"
        serial.serial = profile
        return Workspace(hosts: [host("Direct", folder: "Production"), host("Nested", folder: "Production/Network"), serial,
                                 host("Sibling", folder: "Production-Backup"), host("Root", folder: "")],
                         folders: ["Production", "Production/Empty", "Production-Backup", "Lab"])
    }
    func testRecursiveDeletionCountsImplicitFoldersAndPreservesOtherHosts() throws {
        let original = fixture()
        let plan = try FolderDeletionPlan(path: "Production", mode: .deleteContents, from: original)
        XCTAssertEqual(plan.subfolderCount, 3)
        XCTAssertEqual(plan.containedHosts, Array(original.hosts.prefix(3)))
        XCTAssertEqual(plan.removedHostIDs, Set(original.hosts.prefix(3).map(\.id)))
        XCTAssertEqual(plan.workspace.hosts, Array(original.hosts.suffix(2)))
        XCTAssertEqual(plan.workspace.folders, ["Production-Backup", "Lab"])
        XCTAssertEqual(plan.workspace.version, original.version)
        XCTAssertEqual(try Transfer.decode(Transfer.encode(plan.workspace, format: .json), format: .json), plan.workspace)
    }
    func testKeepHostsAtRootPreservesAllMetadataAndIDs() throws {
        let original = fixture()
        let plan = try FolderDeletionPlan(path: "Production", mode: .keepHosts, from: original)
        var expected = original.hosts
        for index in 0..<3 { expected[index].folder = "" }
        XCTAssertEqual(plan.workspace.hosts, expected)
        XCTAssertEqual(plan.workspace.hosts.map(\.credentialAccount), original.hosts.map(\.credentialAccount))
        XCTAssertEqual(plan.workspace.folders, ["Production-Backup", "Lab"])
        XCTAssertTrue(plan.removedHostIDs.isEmpty)
        XCTAssertTrue(plan.credentialHosts.isEmpty)
    }
    func testKeepNestedHostsMovesToImmediateParentNotRoot() throws {
        let original = fixture()
        let plan = try FolderDeletionPlan(path: "Production/Network", mode: .keepHosts, from: original)
        XCTAssertEqual(plan.parent, "Production")
        XCTAssertEqual(plan.workspace.hosts.map(\.folder), ["Production", "Production", "Production", "Production-Backup", ""])
        XCTAssertEqual(plan.workspace.folders, original.folders)
        XCTAssertEqual(plan.subfolderCount, 1)
    }
    func testEmptyAndImplicitParentPreserved() throws {
        let original = Workspace(folders: ["Outer/Inner", "Other"])
        for mode in FolderDeletionMode.allCases {
            let plan = try FolderDeletionPlan(path: "Outer/Inner", mode: mode, from: original)
            XCTAssertTrue(plan.containedHosts.isEmpty)
            XCTAssertEqual(plan.subfolderCount, 0)
            XCTAssertEqual(plan.workspace.folders, ["Other", "Outer"])
        }
    }
    func testRootAndMissingFolderCannotBeDeleted() {
        for path in ["", "Missing", "Product", "Production/"] {
            XCTAssertThrowsError(try FolderDeletionPlan(path: path, mode: .deleteContents, from: fixture()))
        }
    }
    func testCredentialCandidatesExcludeSerialAndUnrelatedSameEndpoint() throws {
        let original = fixture()
        let plan = try FolderDeletionPlan(path: "Production", mode: .deleteContents, from: original)
        XCTAssertEqual(plan.credentialHosts, Array(original.hosts.prefix(2)))
        XCTAssertEqual(Set(plan.credentialHosts.map(\.credentialAccount)).intersection(original.hosts.suffix(2).map(\.credentialAccount)), [])
    }
    func testApplyCommitsBeforeDisconnectAndCredentialRemoval() throws {
        let plan = try FolderDeletionPlan(path: "Production", mode: .deleteContents, from: fixture())
        var events: [String] = []
        let failures = try plan.apply(persist: { updated in
            XCTAssertEqual(updated, plan.workspace); events.append("persist")
        }, disconnect: { ids in
            XCTAssertEqual(ids, plan.removedHostIDs); events.append("disconnect")
        }, removeCredential: { host in events.append(host.name) })
        XCTAssertTrue(failures.isEmpty)
        XCTAssertEqual(events, ["persist", "disconnect", "Direct", "Nested"])
    }
    func testPersistFailureHasNoIrreversibleSideEffects() throws {
        let plan = try FolderDeletionPlan(path: "Production", mode: .deleteContents, from: fixture())
        XCTAssertThrowsError(try plan.apply(persist: { _ in throw HostError.invalid("Storage failed") }, disconnect: { _ in XCTFail("Must not disconnect") }, removeCredential: { _ in XCTFail("Must not remove credentials") }))
    }
    func testKeychainFailureStillAttemptsAllOtherCredentials() throws {
        let plan = try FolderDeletionPlan(path: "Production", mode: .deleteContents, from: fixture())
        var attempts: [String] = []
        let failures = try plan.apply(persist: { _ in }, disconnect: { _ in }, removeCredential: { host in
            attempts.append(host.name)
            if host.name == "Direct" { throw HostError.invalid("Keychain failed") }
        })
        XCTAssertEqual(attempts, ["Direct", "Nested"])
        XCTAssertEqual(failures.count, 1)
    }
    func testKeepHostsNeverDisconnectsOrRemovesCredentials() throws {
        let plan = try FolderDeletionPlan(path: "Production", mode: .keepHosts, from: fixture())
        var persisted = false
        let failures = try plan.apply(persist: { _ in persisted = true }, disconnect: { _ in XCTFail("Must not disconnect") }, removeCredential: { _ in XCTFail("Must not remove credentials") })
        XCTAssertTrue(persisted)
        XCTAssertTrue(failures.isEmpty)
    }
}
