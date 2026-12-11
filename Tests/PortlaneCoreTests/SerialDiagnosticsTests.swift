import XCTest
@testable import PortlaneCore

final class SerialDiagnosticsTests: XCTestCase {
    private func profile() -> SerialProfile { var p=SerialProfile();p.device="/dev/cu.test";return p }
    private func directory() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true) }
    func testSerialDefaultsAndValidation() throws {
        var p=profile();XCTAssertEqual(p.baud,9600);XCTAssertEqual(p.bits,8);XCTAssertEqual(p.parity,0);XCTAssertEqual(p.stops,1);XCTAssertEqual(p.flow,0);try p.validate()
        p.baud=0;XCTAssertThrowsError(try p.validate());p.baud=115200;p.device="/dev/tty.test";XCTAssertThrowsError(try p.validate())
        p.device="/dev/cu.test/../tty";XCTAssertThrowsError(try p.validate());p.device="/dev/cu.test";p.flow=1;p.rts=1;XCTAssertThrowsError(try p.validate());p.rts=0;try p.validate()
    }
    func testSerialJSONAndCSVRoundtrip() throws {
        var h=Host(name:"Console",folder:"Network");var p=profile();p.baud=115200;p.encoding=1;p.dtr=2;h.serial=p
        let w=Workspace(hosts:[h],folders:["Network"])
        XCTAssertEqual(try Transfer.decode(Transfer.encode(w,format:.json),format:.json),w)
        let csv=try Transfer.decode(Transfer.encode(w,format:.csv),format:.csv)
        XCTAssertEqual(csv.hosts.first?.serial,p);XCTAssertEqual(csv.hosts.first?.name,h.name)
    }
    func testSerialNeverUsesSSHOrCredentials() throws {
        var h=Host(name:"Console");h.serial=profile();try h.validate();XCTAssertNil(h.passwordPrompt)
        XCTAssertThrowsError(try h.arguments());XCTAssertThrowsError(try h.arguments(sftp:true))
        let ssh=Host(name:"Server",address:"server.example.com",username:"admin")
        let output=try Transfer.encode(Workspace(hosts:[h,ssh]),format:.ssh)
        XCTAssertFalse(String(decoding:output,as:UTF8.self).contains("cu.test"));XCTAssertEqual(try Transfer.decode(output,format:.ssh).hosts.count,1)
    }
    func testSerialMergeAndLegacySSH() throws {
        let ssh=Host(name:"Server",address:"server.example.com",username:"admin")
        var h=Host(name:"Console");h.serial=profile();var other=h;other.id=UUID();other.name="New name"
        let old=Workspace(hosts:[ssh,h]);let merged=Transfer.merge(old,incoming:Workspace(hosts:[other]),replace:true)
        XCTAssertEqual(merged.hosts.count,2);XCTAssertEqual(merged.hosts[1].id,h.id);XCTAssertEqual(merged.hosts[1].name,"New name")
        XCTAssertNil(try Transfer.decode(Transfer.encode(Workspace(hosts:[ssh]),format:.json),format:.json).hosts.first?.serial)
    }
    func testMissingDeviceFails() throws {
        var p=profile();p.device="/dev/cu.portlane-test-"+UUID().uuidString;XCTAssertThrowsError(try p.testPort())
    }
    func testDiagnosticStructuredPayload() throws {
        let dir=directory();defer{try? FileManager.default.removeItem(at:dir)}
        let store=DiagnosticStore(directory:dir);let record=DiagnosticRecord(level:.error,event:.sshExited,code:255)
        try store.append(record);let decoded=try XCTUnwrap(store.records().first)
        XCTAssertEqual(decoded.event,.sshExited);XCTAssertEqual(decoded.code,255)
        let json=try XCTUnwrap(JSONSerialization.jsonObject(with:JSONEncoder().encode(record)) as? [String:Any])
        XCTAssertEqual(Set(json.keys),Set(["date","level","event","code","timestampMS"]))
        try store.clear();XCTAssertTrue(store.records().isEmpty)
    }
    func testDiagnosticSizeRotation() throws {
        let dir=directory();defer{try? FileManager.default.removeItem(at:dir)}
        let store=DiagnosticStore(directory:dir,maxBytes:700,chunkBytes:220)
        for i in 0..<30 {try store.append(.init(level:.debug,event:.terminalResized,code:i))}
        let files=try FileManager.default.contentsOfDirectory(at:dir,includingPropertiesForKeys:[.fileSizeKey]);let size=try files.reduce(0){try $0+($1.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0)}
        XCTAssertLessThanOrEqual(size,700);XCTAssertEqual(store.records().last?.code,29);XCTAssertLessThan(store.records().count,30)
    }
    func testDiagnosticAgePruning() throws {
        let dir=directory();defer{try? FileManager.default.removeItem(at:dir)}
        let store=DiagnosticStore(directory:dir,retention:7*86400);try store.append(.init(level:.info,event:.applicationStarted))
        let file=try XCTUnwrap(FileManager.default.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil).first)
        try FileManager.default.setAttributes([.modificationDate:Date(timeIntervalSinceNow:-8*86400)],ofItemAtPath:file.path)
        XCTAssertTrue(store.records().isEmpty)
    }
}
