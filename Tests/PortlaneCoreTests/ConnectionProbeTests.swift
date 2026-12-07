import Foundation
import XCTest
@testable import PortlaneCore

final class ConnectionProbeTests: XCTestCase {
    private let host = Host(name: "Test", address: "127.0.0.1", port: 2222, username: "tester", authentication: .password)
    private let socket = "/tmp/portlane-test.12345678/control"

    func testNoRemoteCommandAndFreshMaster() throws {
        let args = try ConnectionProbe.arguments(for: host, socketPath: socket, savedPassword: true)
        XCTAssertEqual(Array(args.suffix(2)), ["--", "127.0.0.1"])
        XCTAssertTrue(args.contains("-N"))
        XCTAssertTrue(args.contains("-T"))
        XCTAssertFalse(args.contains("true"))
        XCTAssertTrue(args.contains("StrictHostKeyChecking=ask"))
        XCTAssertTrue(args.contains("ClearAllForwardings=yes"))
        XCTAssertTrue(args.contains("ControlPersist=no"))
        XCTAssertTrue(args.contains("NumberOfPasswordPrompts=1"))
        XCTAssertTrue(args.contains("-F"))
        XCTAssertTrue(args.contains("ControlMaster=yes"))
        XCTAssertFalse(args.contains("ControlMaster=no"))
        XCTAssertFalse(args.contains("ControlPath=none"))
    }
    func testUnsafeSocketPathsRejected() throws {
        for path in ["relative", "/tmp/%h", "/tmp/a\nb", "/tmp/" + String(repeating: "x", count: 90)] {
            XCTAssertThrowsError(try ConnectionProbe.arguments(for: host, socketPath: path, savedPassword: false))
        }
    }
    func testOpenSSHResolvesProbeOptions() throws {
        guard FileManager.default.isExecutableFile(atPath: "/usr/bin/ssh") else { throw XCTSkip("OpenSSH unavailable") }
        let proc = Process(), output = Pipe()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
        proc.arguments = ["-G"] + (try ConnectionProbe.arguments(for: host, socketPath: socket, savedPassword: true))
        proc.standardOutput = output; proc.standardError = FileHandle.nullDevice
        try proc.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        XCTAssertEqual(proc.terminationStatus, 0)
        let lines = String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
        XCTAssertTrue(lines.contains("controlmaster true") || lines.contains("controlmaster yes"))
        XCTAssertTrue(lines.contains("controlpath \(socket)"))
        XCTAssertTrue(lines.contains("sessiontype none"))
        XCTAssertTrue(lines.contains("clearallforwardings yes"))
        XCTAssertTrue(lines.contains("port 2222"))
        XCTAssertTrue(lines.contains("user tester"))
    }
    func testReconnectPolicy() {
        XCTAssertTrue(ReconnectPolicy.useSavedPassword(previouslyAllowed: true, usedSavedPassword: true, exitCode: 0, startupFailed: false))
        XCTAssertFalse(ReconnectPolicy.useSavedPassword(previouslyAllowed: true, usedSavedPassword: true, exitCode: 255, startupFailed: false))
        XCTAssertFalse(ReconnectPolicy.useSavedPassword(previouslyAllowed: false, usedSavedPassword: false, exitCode: 255, startupFailed: false))
        XCTAssertFalse(ReconnectPolicy.useSavedPassword(previouslyAllowed: true, usedSavedPassword: false, exitCode: nil, startupFailed: true))
        XCTAssertTrue(ReconnectPolicy.useSavedPassword(previouslyAllowed: true, usedSavedPassword: false, exitCode: 255, startupFailed: false))
    }
}
