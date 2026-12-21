import XCTest
@testable import PortlaneCore

final class FolderPathsTests: XCTestCase {
    func testListsExplicitImplicitAndNestedFoldersOnlyOnce() {
        XCTAssertEqual(FolderPaths.all(["", "Production/Servers/Linux", "Production/Servers", "Lab", "Production"]),
                       ["Lab", "Production", "Production/Servers", "Production/Servers/Linux"])
        XCTAssertEqual(FolderPaths.all([""]), [])
    }
    func testNewFolderNormalization() throws {
        XCTAssertEqual(try FolderPaths.normalizeNew(" Production / Servers "), "Production/Servers")
        for invalid in ["", "  ", "/Lab", "Lab/", "Lab//Test", "Lab/ /Test", "Lab/..", "Lab/.", "Lab\nTest"] {
            XCTAssertThrowsError(try FolderPaths.normalizeNew(invalid), "Unexpected valid path: \(invalid)")
        }
    }
    func testAddingFolderPreservesHostAndMetadata() throws {
        let host = PortlaneCore.Host(name: "Server", address: "server.example.com", username: "admin", folder: "Production/Servers")
        let workspace = Workspace(hosts: [host], folders: ["Lab"])
        let updated = try FolderPaths.adding(" New / Network ", to: workspace)
        XCTAssertEqual(updated.hosts, workspace.hosts)
        XCTAssertEqual(updated.version, workspace.version)
        XCTAssertEqual(updated.folders, ["Lab", "New/Network"])
        XCTAssertEqual(try Transfer.decode(Transfer.encode(updated, format: .json), format: .json), updated)
    }
    func testRejectsDuplicateExplicitAndImplicitFolders() throws {
        let host = PortlaneCore.Host(name: "Server", address: "server.example.com", folder: "Production/Servers")
        let workspace = Workspace(hosts: [host], folders: ["Lab"])
        for duplicate in ["Lab", "Production", "Production/Servers", " Production / Servers "] {
            XCTAssertThrowsError(try FolderPaths.adding(duplicate, to: workspace))
        }
        XCTAssertNoThrow(try FolderPaths.adding("Production/New", to: workspace))
    }
    func testRenamePreservesSubtreeAndHostIdentity() throws {
        let host = PortlaneCore.Host(name: "Server", address: "server.example.com", folder: "Lab/Old/Nested")
        let workspace = Workspace(hosts: [host], folders: ["Lab/Old/Empty", "Lab/Older"])
        let updated = try FolderPaths.renaming("Lab/Old", to: " New ", in: workspace)
        var expected = host; expected.folder = "Lab/New/Nested"
        XCTAssertEqual(updated.hosts, [expected])
        XCTAssertEqual(updated.folders, ["Lab/New/Empty", "Lab/Older"])
        XCTAssertEqual(try FolderPaths.renaming("Lab/Old", to: "Old", in: workspace), workspace)
        for invalid in ["Older", "", "A/B", ".."] {
            XCTAssertThrowsError(try FolderPaths.renaming("Lab/Old", to: invalid, in: workspace))
        }
        XCTAssertThrowsError(try FolderPaths.renaming("Missing", to: "New", in: workspace))
    }
}
