import Foundation
import XCTest
@testable import PortlaneCore

final class ConnectionDurationTests: XCTestCase {
    private let marker = "/tmp/portlane-ready.Abc123XY/ready"
    func testNotStartedUntilReadyAndResets() {
        var duration = ConnectionDuration()
        XCTAssertNil(duration.display(at: 100))
        duration.markConnected(at: 100)
        XCTAssertEqual(duration.display(at: 100), "00:00:00")
        XCTAssertEqual(duration.display(at: 161.99), "00:01:01")
        duration.reset()
        XCTAssertNil(duration.display(at: 162))
        duration.markConnected(at: 200)
        XCTAssertEqual(duration.display(at: 201), "00:00:01")
    }
    func testDuplicateReadyDoesNotRestartAndHandlesLongSessions() {
        var duration = ConnectionDuration()
        duration.markConnected(at: 20)
        duration.markConnected(at: 30)
        XCTAssertEqual(duration.display(at: 20 + 360000 + 3661), "101:01:01")
        XCTAssertEqual(duration.display(at: 19), "00:00:00")
        XCTAssertNil(duration.display(at: .infinity))
    }
    func testInvalidUptimeIgnored() {
        var duration = ConnectionDuration()
        for time in [-1, Double.nan, Double.infinity] { duration.markConnected(at: time) }
        XCTAssertNil(duration.startedAt)
    }
    func testMarkerUsesOnlyFixedPathAndPreservesBaseOptions() throws {
        let base = try Host(name:"Test",address:"example.test",username:"admin").arguments()
        let args = try XCTUnwrap(SSHConnectionMarker.arguments(base,markerPath:marker))
        XCTAssertEqual(Array(args.prefix(4)),["-o","PermitLocalCommand=yes","-o","LocalCommand=/usr/bin/touch \(marker) 2>/dev/null || :"])
        XCTAssertEqual(Array(args.dropFirst(6)),base)
        XCTAssertTrue(args.contains("StrictHostKeyChecking=ask"))
        XCTAssertTrue(args.contains("ControlMaster=no"))
        XCTAssertEqual(Array(args[4..<6]),["-o","EnableEscapeCommandline=no"])
    }
    func testPasswordBrokerCallbackRetainedAndUnsafeCommandRejected() throws {
        let base = try Host(name:"Test",address:"example.test",username:"admin",authentication:.password).arguments(savedPassword:true)
        let hook = SSHConnectionMarker.passwordAcceptedCommand
        let broker = ["-o","PermitLocalCommand=yes","-o","LocalCommand="+hook]+base
        let args = try XCTUnwrap(SSHConnectionMarker.arguments(broker,markerPath:marker))
        XCTAssertEqual(args[3],"LocalCommand=/usr/bin/touch \(marker) 2>/dev/null || :; "+hook)
        XCTAssertEqual(Array(args.dropFirst(6)),broker)
        XCTAssertNil(SSHConnectionMarker.arguments(["-o","LocalCommand=untrusted"]+base,markerPath:marker))
    }
    func testUnsafeMarkerPathsRejected() throws {
        let base = try Host(name:"Test",address:"example.test").arguments()
        for path in [marker+"\n", marker+";touch /tmp/unexpected", "/tmp/portlane-ready.%h/ready", "/tmp/portlane-ready.12345678/../ready", "/tmp/other/ready"] {
            XCTAssertNil(SSHConnectionMarker.arguments(base,markerPath:path),path)
        }
        XCTAssertNil(SSHConnectionMarker.arguments([],markerPath:marker))
    }
    func testFixedCommandCreatesMarkerAndInvokesExistingCallback() throws {
        let folder = URL(fileURLWithPath:"/tmp/portlane-ready." + String(UUID().uuidString.prefix(8)))
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer {try? FileManager.default.removeItem(at:folder)}
        let ready = folder.appendingPathComponent("ready"), accepted = folder.appendingPathComponent("accepted")
        let helper = folder.appendingPathComponent("fake helper")
        try "#!/bin/sh\nprintf '%s' \"$*\" > \"$PORTLANE_TEST_ACCEPTED\"\n".write(to:helper,atomically:true,encoding:.utf8)
        try FileManager.default.setAttributes([.posixPermissions:0o700],ofItemAtPath:helper.path)
        let base = ["-o","LocalCommand="+SSHConnectionMarker.passwordAcceptedCommand,"--","example.test"]
        let args = try XCTUnwrap(SSHConnectionMarker.arguments(base,markerPath:ready.path))
        let command = String(args[3].dropFirst("LocalCommand=".count))
        let child=Process();child.executableURL=URL(fileURLWithPath:"/bin/sh");child.arguments=["-c",command]
        var env=ProcessInfo.processInfo.environment;env["SSH_ASKPASS"]=helper.path;env["PORTLANE_TEST_ACCEPTED"]=accepted.path;child.environment=env
        try child.run();child.waitUntilExit()
        XCTAssertEqual(child.terminationStatus,0)
        XCTAssertTrue(FileManager.default.fileExists(atPath:ready.path))
        XCTAssertEqual(try String(contentsOf:accepted,encoding:.utf8),"--portlane-password-accepted --local-command")
    }
    func testOpenSSHResolvesExplicitMarkerInsteadOfConfiguredLocalCommand() throws {
        guard FileManager.default.isExecutableFile(atPath:"/usr/bin/ssh") else {throw XCTSkip("OpenSSH client unavailable")}
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:false)
        defer {try? FileManager.default.removeItem(at:directory)}
        let config = directory.appendingPathComponent("config")
        try "Host *\n    PermitLocalCommand yes\n    LocalCommand /usr/bin/false\n    EnableEscapeCommandline yes\n".write(to:config,atomically:true,encoding:.utf8)
        let base = ["-F",config.path] + (try Host(name:"Test",address:"example.test",username:"admin").arguments())
        let broker = ["-o","LocalCommand="+SSHConnectionMarker.passwordAcceptedCommand]+base
        for candidate in [base,broker] {
            let args = try XCTUnwrap(SSHConnectionMarker.arguments(candidate,markerPath:marker))
            let proc=Process(), output=Pipe()
            proc.executableURL=URL(fileURLWithPath:"/usr/bin/ssh");proc.arguments=["-G"]+args
            proc.standardOutput=output;proc.standardError=FileHandle.nullDevice
            try proc.run();let data=output.fileHandleForReading.readDataToEndOfFile();proc.waitUntilExit()
            let lines=String(decoding:data,as:UTF8.self).split(separator:"\n").map(String.init)
            XCTAssertEqual(proc.terminationStatus,0)
            XCTAssertTrue(lines.contains("permitlocalcommand yes"))
            XCTAssertTrue(lines.contains("localcommand "+String(args[3].dropFirst("LocalCommand=".count))))
            XCTAssertFalse(lines.contains("localcommand /usr/bin/false"))
            XCTAssertTrue(lines.contains("enableescapecommandline no"))
            XCTAssertTrue(lines.contains("controlmaster false") || lines.contains("controlmaster no"))
        }
    }
}
