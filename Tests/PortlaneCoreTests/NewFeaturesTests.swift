import XCTest
@testable import PortlaneCore
import Foundation

final class NewFeaturesTests:XCTestCase {
    func testQuickConnect() throws {
        let h=try QuickConnect.parse("ssh -p 2222 admin@server.example.com")
        XCTAssertEqual(h.username,"admin");XCTAssertEqual(h.address,"server.example.com");XCTAssertEqual(h.port,2222)
        XCTAssertEqual(try QuickConnect.parse("root@[2001:db8::1] -p 22").address,"2001:db8::1")
        XCTAssertEqual(try QuickConnect.parse("192.0.2.1").port,22)
    }
    func testQuickConnectRejectsCommands() {
        for input in ["ssh", "ssh -o ProxyCommand=foo host", "ssh host; ls", "ssh user@@host", "ssh host -p 0", "ssh host -p 22 -p 23", "ssh -p", "ssh user@host whoami", "ssh user@host\nls"] {XCTAssertThrowsError(try QuickConnect.parse(input),input)}
    }
    func testPalettes() {
        XCTAssertEqual(TerminalPalette.all.count,14);XCTAssertEqual(Set(TerminalPalette.all.map(\.name)).count,14)
        for p in TerminalPalette.all {XCTAssertEqual(p.ansi.count,16,p.name);XCTAssertTrue(([p.background,p.foreground]+p.ansi).allSatisfy(TerminalPalette.valid),p.name)}
    }
    func testHostAppearanceCompatibility() throws {
        var host=Host(name:"Router",address:"192.0.2.1",username:"admin")
        let account=host.credentialAccount
        host.terminalTheme="Nord";host.terminalFont="Menlo";host.terminalFontSize=12
        let result=try Transfer.decode(Transfer.encode(Workspace(hosts:[host]),format:.json),format:.json)
        XCTAssertEqual(result.hosts.first,host);XCTAssertEqual(result.hosts.first?.credentialAccount,account)
        host.terminalFontSize = -1;XCTAssertThrowsError(try host.validate())
    }
    func testSFTPEncodingAndPathSafety() throws {
        var b=SFTPBuffer();b.byte(103);b.u32(7);b.u64(UInt64.max);b.string("a file ü")
        XCTAssertEqual(try b.readByte(),103);XCTAssertEqual(try b.read32(),7);XCTAssertEqual(try b.read64(),UInt64.max);XCTAssertEqual(try b.readString(),"a file ü");XCTAssertThrowsError(try b.readByte())
        XCTAssertEqual(try SFTPClient.child("/home","my file"),"/home/my file")
        for name in ["","..",".","/tmp","../a","a\0b"] {XCTAssertThrowsError(try SFTPClient.child("/",name))}
    }
    private func frame(_ encode:(inout SFTPBuffer)->Void)->Data {var b=SFTPBuffer();encode(&b);var frame=SFTPBuffer();frame.blob(b.data);return frame.data}
    private func status(_ id:UInt32,_ code:UInt32)->Data {frame{$0.byte(101);$0.u32(id);$0.u32(code);$0.string("test status");$0.string("")}}
    private func withClient(_ responses:Data,body:(SFTPClient,URL)throws->Void)throws {
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString);try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false);defer{try? FileManager.default.removeItem(at:folder)}
        let source=folder.appendingPathComponent("responses"),sink=folder.appendingPathComponent("requests");try responses.write(to:source);try Data().write(to:sink)
        let input=try FileHandle(forReadingFrom:source),output=try FileHandle(forWritingTo:sink);defer{try? input.close();try? output.close()};try body(SFTPClient(input:input,output:output),folder)
    }
    func testSFTPDirectoryProtocol() throws {
        var responses=frame{$0.byte(2);$0.u32(3)}
        responses += frame{$0.byte(104);$0.u32(1);$0.u32(1);$0.string("/home/admin");$0.string("");$0.u32(0)}
        responses += frame{$0.byte(102);$0.u32(2);$0.blob(Data([1,2]))}
        responses += frame{$0.byte(104);$0.u32(3);$0.u32(1);$0.string("data file");$0.string("");$0.u32(5);$0.u64(999);$0.u32(0x81A4)}
        responses += status(4,1);responses += status(5,0)
        try withClient(responses){client,_ in try client.initialize();XCTAssertEqual(try client.realpath("."),"/home/admin");let entries=try client.list("/home/admin");XCTAssertEqual(entries.count,1);XCTAssertEqual(entries[0].name,"data file");XCTAssertEqual(entries[0].size,999);XCTAssertTrue(entries[0].regular)}
    }
    func testSFTPRejectsMalformedResponse() throws {
        try withClient(Data([0,0,0,5,2,0])){c,_ in XCTAssertThrowsError(try c.initialize())}
        try withClient(frame{$0.byte(104);$0.u32(999);$0.u32(0)}){c,_ in XCTAssertThrowsError(try c.realpath("."))}
    }
    func testSFTPDownloadAndNoOverwrite() throws {
        let payload=Data("binary\0data".utf8)
        func attrs(_ id:UInt32)->Data {frame{$0.byte(105);$0.u32(id);$0.u32(5);$0.u64(UInt64(payload.count));$0.u32(0o100600)}}
        var responses=attrs(1);responses += frame{$0.byte(102);$0.u32(2);$0.blob(Data([7]))};responses += attrs(3);responses += frame{$0.byte(103);$0.u32(4);$0.blob(payload)};responses += status(5,1);responses += status(6,0)
        try withClient(responses){client,folder in let output=folder.appendingPathComponent("download");try client.download("/remote",to:output,cancel:{false},progress:{_ in});XCTAssertEqual(try Data(contentsOf:output),payload)}
        try withClient(responses){client,folder in let output=folder.appendingPathComponent("download");let previous=Data("existing".utf8);try previous.write(to:output);XCTAssertThrowsError(try client.download("/remote",to:output,cancel:{false},progress:{_ in}));XCTAssertEqual(try Data(contentsOf:output),previous)}
    }
    func testSFTPUploadAndCancellation() throws {
        func attrs(_ id:UInt32,_ size:UInt64,_ mode:UInt32)->Data {frame{$0.byte(105);$0.u32(id);$0.u32(5);$0.u64(size);$0.u32(mode)}}
        var responses=attrs(1,0,0o40700);responses += status(2,2)
        responses += frame{$0.byte(102);$0.u32(3);$0.blob(Data([7]))};responses += status(4,0)
        responses += attrs(5,5,0o100600);responses += status(6,0);responses += attrs(7,5,0o100600);responses += attrs(8,0,0o40700);responses += status(9,0)
        try withClient(responses){client,folder in let local=folder.appendingPathComponent("input");try Data("hello".utf8).write(to:local);var bytes:UInt64=0;try client.upload(local,to:"/remote",cancel:{false},progress:{bytes=$0});XCTAssertEqual(bytes,5)}
        try withClient(Data()){client,folder in let local=folder.appendingPathComponent("input");try Data("hello".utf8).write(to:local);XCTAssertThrowsError(try client.upload(local,to:"/remote",cancel:{true},progress:{_ in}))}
    }
    func testSFTPUploadRefusesExistingDestination()throws {
        func attrs(_ id:UInt32,_ mode:UInt32)->Data {frame{$0.byte(105);$0.u32(id);$0.u32(4);$0.u32(mode)}}
        try withClient(attrs(1,0o40700)+attrs(2,0o100600)){client,folder in
            let file=folder.appendingPathComponent("input");try Data([1]).write(to:file)
            XCTAssertThrowsError(try client.upload(file,to:"/remote",cancel:{false},progress:{_ in XCTFail()})){XCTAssertTrue($0.localizedDescription.contains("already exists"))}
        }
    }
    func testSFTPUploadDoesNotPublishWrongSize()throws {
        func attrs(_ id:UInt32,_ size:UInt64,_ mode:UInt32)->Data {frame{$0.byte(105);$0.u32(id);$0.u32(5);$0.u64(size);$0.u32(mode)}}
        var responses=attrs(1,0,0o40700)+status(2,2)
        responses += frame{$0.byte(102);$0.u32(3);$0.blob(Data([7]))};responses += status(4,0)
        responses += attrs(5,9,0o100600);responses += status(6,0)
        try withClient(responses){client,folder in
            let file=folder.appendingPathComponent("input");try Data([1]).write(to:file)
            XCTAssertThrowsError(try client.upload(file,to:"/remote",cancel:{false},progress:{_ in})){XCTAssertTrue($0.localizedDescription.contains(".part"))}
        }
    }
    func testNativeSFTPServerIfAvailable() throws {
        let paths=["/usr/libexec/sftp-server","/usr/lib/openssh/sftp-server"]
        guard let executable=paths.first(where:{FileManager.default.isExecutableFile(atPath:$0)}) else {throw XCTSkip("OpenSSH SFTP subsystem binary not installed in this test environment.")}
        let proc=Process(),inPipe=Pipe(),outPipe=Pipe();proc.executableURL=URL(fileURLWithPath:executable);proc.standardInput=inPipe;proc.standardOutput=outPipe;proc.standardError=FileHandle.standardError;try proc.run();defer{try? inPipe.fileHandleForWriting.close();if proc.isRunning{proc.terminate()};proc.waitUntilExit()}
        let client=SFTPClient(input:outPipe.fileHandleForReading,output:inPipe.fileHandleForWriting);try client.initialize()
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString);try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false);defer{try? FileManager.default.removeItem(at:folder)}
        let remote=folder.path+"/remote";try client.mkdir(remote);let local=folder.appendingPathComponent("source");try Data("portlane integration".utf8).write(to:local)
        try client.upload(local,to:remote+"/test.txt",cancel:{false},progress:{_ in});XCTAssertEqual(try client.list(remote).map(\.name),["test.txt"])
        try client.rename(remote+"/test.txt",to:remote+"/renamed.txt");let downloaded=folder.appendingPathComponent("copy");try client.download(remote+"/renamed.txt",to:downloaded,cancel:{false},progress:{_ in});XCTAssertEqual(try Data(contentsOf:local),try Data(contentsOf:downloaded));try client.remove(remote+"/renamed.txt",directory:false);try client.remove(remote,directory:true)
    }
}
