import XCTest
@testable import PortlaneCore

final class SSHKeyFilesTests: XCTestCase {
    func testAuthenticationOrderAndDefault() throws {
        XCTAssertEqual(Authentication.allCases, [.automatic, .defaultKey, .key, .agent, .password])
        XCTAssertEqual(Host().authMode, .automatic)
        XCTAssertEqual(Host(identityFile: "/tmp/legacy-key").authMode, .key)
        for mode in Authentication.allCases {
            let host = Host(authentication: mode)
            XCTAssertEqual(try JSONDecoder().decode(Host.self, from: JSONEncoder().encode(host)).authMode, mode)
        }
    }

    func testAutomaticPasswordPreservesNegotiation() throws {
        var host = Host(name: "Server", address: "example.org", username: "root", authentication: .automatic)
        XCTAssertNotNil(host.passwordPrompt)
        let args = try host.arguments(savedPassword: true)
        XCTAssertFalse(args.contains("PubkeyAuthentication=no"))
        XCTAssertFalse(args.contains("/dev/null"))
        XCTAssertFalse(args.contains("PreferredAuthentications=password"))
        host.identityFile = "invalid-reference"
        XCTAssertThrowsError(try host.arguments())
        host.jumpHost = "bastion"
        XCTAssertNil(host.passwordPrompt)
    }

    func testInheritanceAndOverride() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let first = dir.appendingPathComponent("first key").path
        let second = dir.appendingPathComponent("second key").path
        XCTAssertTrue(FileManager.default.createFile(atPath: first, contents: Data()))
        XCTAssertTrue(FileManager.default.createFile(atPath: second, contents: Data()))
        var host = Host(name: "Server", address: "example.org", username: "root", identityFile: second, authentication: .defaultKey)
        for sftp in [false, true] {
            let args = try host.arguments(sftp: sftp, defaultKeyFile: first)
            XCTAssertTrue(args.contains(first)); XCTAssertFalse(args.contains(second))
            XCTAssertTrue(args.contains("IdentitiesOnly=yes"))
        }
        XCTAssertTrue(try ConnectionProbe.arguments(for: host, socketPath: "/tmp/pl-test", savedPassword: false, defaultKeyFile: second).contains(second))
        XCTAssertThrowsError(try host.arguments(defaultKeyFile: ""))
        XCTAssertThrowsError(try host.arguments(defaultKeyFile: dir.path))
        host.authentication = .key
        XCTAssertTrue(try host.arguments(defaultKeyFile: first).contains(second))
        host.authentication = .password
        XCTAssertFalse(try host.arguments(defaultKeyFile: first).contains("-i"))
        host.authentication = .agent
        XCTAssertFalse(try host.arguments(defaultKeyFile: first).contains("-i"))
        host.authentication = .defaultKey
        XCTAssertEqual(try JSONDecoder().decode(Host.self, from: JSONEncoder().encode(host)).authMode, .defaultKey)
    }
}
