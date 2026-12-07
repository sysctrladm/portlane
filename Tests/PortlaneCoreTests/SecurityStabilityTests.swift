import Foundation
import XCTest
@testable import PortlaneCore
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

final class SecurityStabilityTests: XCTestCase {
    private var host: PortlaneCore.Host { PortlaneCore.Host(name:"Router",address:"router.example",username:"admin",authentication:.password) }
    private func inDirectory(_ body:(URL)throws->Void)throws {
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer {try? FileManager.default.removeItem(at:dir)}
        try body(dir)
    }
    func testSSHControlCharactersRejected() {
        for suffix in ["\n","\r","\t","\0","\u{1B}"] {
            var h=host;h.address += suffix;XCTAssertThrowsError(try h.validate())
            h=host;h.username += suffix;XCTAssertThrowsError(try h.validate())
            h=host;h.jumpHost="jump.example"+suffix;XCTAssertThrowsError(try h.validate())
        }
    }
    func testForwardingOffAndNoReusedMasterByDefault()throws {
        let args=try host.arguments()
        for option in ["ForwardAgent=no","ForwardX11=no","ForwardX11Trusted=no","ClearAllForwardings=yes","PermitLocalCommand=no","StrictHostKeyChecking=ask","ControlMaster=no","ControlPath=none"] {XCTAssertTrue(args.contains(option),option)}
    }
    func testForwardingOptInOnlyForTerminal()throws {
        let args=try host.arguments(allowAgentForwarding:true,allowX11Forwarding:true,allowConfiguredForwarding:true)
        for option in ["ForwardAgent=yes","ForwardX11=yes","ClearAllForwardings=no"] {XCTAssertTrue(args.contains(option),option)}
        for flags in [(true,false),(false,true)] {
            let restricted=try host.arguments(sftp:flags.0,test:flags.1,allowAgentForwarding:true,allowX11Forwarding:true,allowConfiguredForwarding:true)
            for option in ["ForwardAgent=no","ForwardX11=no","ClearAllForwardings=yes"] {XCTAssertTrue(restricted.contains(option),option)}
        }
    }
    func testPasswordValidatedBeforeSave()throws {
        for password in ["bad\nsecret","bad\rsecret","bad\0secret",String(repeating:"x",count:4097)] {
            XCTAssertThrowsError(try HostDraftValidation.validatePasswordForSave(host,password:password,remember:true,hasMatchingCredential:false))
        }
        XCTAssertNoThrow(try HostDraftValidation.validatePasswordForSave(host,password:String(repeating:"x",count:4096),remember:true,hasMatchingCredential:false))
    }
    func testWorkspaceNestingAndFieldLimits()throws {
        let nested=Array(repeating:"folder",count:33).joined(separator:"/")
        var h=host;h.folder=nested;XCTAssertThrowsError(try h.validate())
        XCTAssertThrowsError(try Workspace(folders:[nested]).validated())
        h=host;h.name=String(repeating:"a",count:1025);XCTAssertThrowsError(try h.validate())
    }
    func testSpreadsheetSafeCSVIsExplicit()throws {
        var h=host;h.name="=SUM(1+2)";let w=Workspace(hosts:[h])
        let raw=try Transfer.encode(w,format:.csv)
        let safe=try Transfer.encode(w,format:.csv,spreadsheetSafe:true)
        XCTAssertEqual(try Transfer.decode(raw,format:.csv).hosts.first?.name,h.name)
        XCTAssertTrue(String(decoding:safe,as:UTF8.self).contains("\"'=SUM(1+2)\""))
    }
    func testPrivateWriteAtomicallyReplacesAndUses0600()throws {
        try inDirectory { dir in
            let target=dir.appendingPathComponent("hosts.json")
            try PrivateFile.write(Data("one".utf8),to:target)
            try PrivateFile.write(Data("two".utf8),to:target)
            XCTAssertEqual(try Data(contentsOf:target),Data("two".utf8))
            let attrs=try FileManager.default.attributesOfItem(atPath:target.path)
            XCTAssertEqual((attrs[.posixPermissions] as? NSNumber)?.intValue,0o600)
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath:dir.path),["hosts.json"])
        }
    }
    func testPrivateWriteDoesNotFollowDestinationSymlink()throws {
        try inDirectory {dir in
            let original=dir.appendingPathComponent("original"),target=dir.appendingPathComponent("link")
            try Data("preserved".utf8).write(to:original)
            try FileManager.default.createSymbolicLink(at:target,withDestinationURL:original)
            try PrivateFile.write(Data("replacement".utf8),to:target)
            XCTAssertEqual(try Data(contentsOf:original),Data("preserved".utf8))
            XCTAssertEqual(try Data(contentsOf:target),Data("replacement".utf8))
        }
    }
    func testStalledSFTPReadTimesOutAndInvalidatesConnection()throws {
        let incoming=Pipe(),outgoing=Pipe()
        let client=SFTPClient(input:incoming.fileHandleForReading,output:outgoing.fileHandleForWriting,timeout:0.1)
        let start=ProcessInfo.processInfo.systemUptime
        XCTAssertThrowsError(try client.initialize()){XCTAssertTrue($0.localizedDescription.contains("timed out"))}
        XCTAssertLessThan(ProcessInfo.processInfo.systemUptime-start,3)
        XCTAssertThrowsError(try client.initialize()){if case SFTPError.cancelled = $0 {} else {XCTFail("Expected invalidated transport")}}
        withExtendedLifetime((incoming,outgoing)){}
    }
    func testPartialSFTPPacketCannotHang()throws {
        let incoming=Pipe(),outgoing=Pipe()
        try incoming.fileHandleForWriting.write(contentsOf:Data([0,0,0,5,2]))
        let client=SFTPClient(input:incoming.fileHandleForReading,output:outgoing.fileHandleForWriting,timeout:0.1)
        XCTAssertThrowsError(try client.initialize()){XCTAssertTrue($0.localizedDescription.contains("timed out"))}
        withExtendedLifetime((incoming,outgoing)){}
    }
    func testStalledSFTPWriteTimesOut()throws {
        let incoming=Pipe(),outgoing=Pipe(),fd=outgoing.fileHandleForWriting.fileDescriptor
        let flags=fcntl(fd,F_GETFL)
        XCTAssertGreaterThanOrEqual(fcntl(fd,F_SETFL,flags | O_NONBLOCK),0)
        let buffer=[UInt8](repeating:0,count:4096)
        while true {
            let n=buffer.withUnsafeBytes{write(fd,$0.baseAddress,$0.count)}
            if n<0 {if errno==EINTR {continue};XCTAssertEqual(errno,EAGAIN);break}
            XCTAssertGreaterThan(n,0)
        }
        let client=SFTPClient(input:incoming.fileHandleForReading,output:outgoing.fileHandleForWriting,timeout:0.1)
        XCTAssertThrowsError(try client.initialize()){XCTAssertTrue($0.localizedDescription.contains("timed out"))}
        withExtendedLifetime((incoming,outgoing)){}
    }
    func testBlockedSFTPReadCanBeCancelled()throws {
        let incoming=Pipe(),outgoing=Pipe()
        let client=SFTPClient(input:incoming.fileHandleForReading,output:outgoing.fileHandleForWriting,timeout:5)
        DispatchQueue.global().asyncAfter(deadline:.now()+0.05){client.invalidate()}
        let start=ProcessInfo.processInfo.systemUptime
        XCTAssertThrowsError(try client.initialize()){if case SFTPError.cancelled = $0 {} else {XCTFail("Expected cancelled transport")}}
        XCTAssertLessThan(ProcessInfo.processInfo.systemUptime-start,3)
        withExtendedLifetime((incoming,outgoing)){}
    }
    func testSFTPUploadRejectsSymlinkAndDirectory()throws {
        try inDirectory {dir in
            let original=dir.appendingPathComponent("original"),link=dir.appendingPathComponent("link")
            try Data("private".utf8).write(to:original)
            try FileManager.default.createSymbolicLink(at:link,withDestinationURL:original)
            let incoming=Pipe(),outgoing=Pipe()
            let client=SFTPClient(input:incoming.fileHandleForReading,output:outgoing.fileHandleForWriting,timeout:0.1)
            for source in [link,dir] {XCTAssertThrowsError(try client.upload(source,to:"/remote",cancel:{false},progress:{_ in}))}
            withExtendedLifetime((incoming,outgoing)){}
        }
    }
    func testDownloadLimitChecksAdvertisedSizeBeforeNetwork()throws {
        try inDirectory {dir in
            let incoming=Pipe(),outgoing=Pipe()
            let client=SFTPClient(input:incoming.fileHandleForReading,output:outgoing.fileHandleForWriting,timeout:0.1)
            let target=dir.appendingPathComponent("download")
            XCTAssertThrowsError(try client.download("/remote",to:target,maxBytes:1,expectedSize:2,cancel:{false},progress:{_ in})){XCTAssertTrue($0.localizedDescription.contains("limit"))}
            XCTAssertFalse(FileManager.default.fileExists(atPath:target.path))
            withExtendedLifetime((incoming,outgoing)){}
        }
    }
    func testSSHDiagnosticClassificationDoesNotReturnRawDetails()throws {
        let samples:[(String,DiagnosticEvent)]=[("ssh: connect to host secret.example port 22: Connection refused",.sshConnectionRefused),("Could not resolve hostname private.example",.sshDNSFailed),("user@private: Permission denied (publickey,password).",.sshAuthenticationRejected),("REMOTE HOST IDENTIFICATION HAS CHANGED",.sshHostKeyRejected),("Connection timed out",.sshConnectionTimeout),("Unable to negotiate with private.example",.sshNegotiationFailed)]
        for (text,event) in samples {XCTAssertEqual(DiagnosticEvent.sshError(text),event)}
        let record=DiagnosticRecord(level:.error,event:DiagnosticEvent.sshError(samples[0].0)!)
        XCTAssertFalse(String(decoding:try JSONEncoder().encode(record),as:UTF8.self).contains("secret.example"))
        XCTAssertNil(DiagnosticEvent.sshError("unrecognized text"))
    }
}
