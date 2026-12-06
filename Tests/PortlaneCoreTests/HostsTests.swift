import XCTest
@testable import PortlaneCore

final class HostsTests: XCTestCase {
    let host = Host(name:"Production, \"primary\"",address:"192.0.2.10",port:2222,username:"admin",folder:"Production/API",identityFile:"~/.ssh/key",jumpHost:"admin@bastion")
    func testJSONRoundTrip() throws { let w=Workspace(hosts:[host],folders:["Production/API","Empty"]); XCTAssertEqual(try Transfer.decode(Transfer.encode(w,format:.json),format:.json),w) }
    func testCSVRoundTrip() throws { let w=Workspace(hosts:[host]);let h=try XCTUnwrap(Transfer.decode(Transfer.encode(w,format:.csv),format:.csv).hosts.first);XCTAssertEqual(h.name,host.name);XCTAssertEqual(h.folder,host.folder);XCTAssertEqual(h.port,host.port);XCTAssertEqual(h.identityFile,host.identityFile);XCTAssertEqual(h.jumpHost,host.jumpHost) }
    func testSSHImport() throws { let input="""
        Host prod backup
            HostName 192.0.2.1
            User admin
            Port 2200
            ProxyCommand touch /tmp/not-run
        Host *
            User nobody
        Match all
            Port 22
        """;let hosts=try Transfer.decode(Data(input.utf8),format:.ssh).hosts;XCTAssertEqual(hosts.count,2);XCTAssertEqual(hosts[0].port,2200);XCTAssertEqual(hosts[1].username,"admin") }
    func testSSHExport() throws {let data=try Transfer.encode(Workspace(hosts:[host]),format:.ssh);let imported=try XCTUnwrap(Transfer.decode(data,format:.ssh).hosts.first);XCTAssertEqual(imported.address,host.address);XCTAssertEqual(imported.port,host.port);XCTAssertEqual(imported.jumpHost,host.jumpHost)}
    func testMerge() {var other=host;other.name="New name";other.id=UUID();let w=Workspace(hosts:[host]);XCTAssertEqual(Transfer.merge(w,incoming:Workspace(hosts:[other]),replace:false).hosts,[host]);let replaced=Transfer.merge(w,incoming:Workspace(hosts:[other]),replace:true).hosts;XCTAssertEqual(replaced.count,1);XCTAssertEqual(replaced.first?.id,host.id);XCTAssertEqual(replaced.first?.name,"New name")}
    func testRejectInvalidInputs() throws {var h=host;h.address="-oProxyCommand=evil";XCTAssertThrowsError(try h.validate());h=host;h.port=65536;XCTAssertThrowsError(try h.validate());h=host;h.jumpHost="foo; touch /tmp/test";XCTAssertThrowsError(try h.arguments());XCTAssertThrowsError(try Transfer.decode(Data("name,address\n\"unfinished,example.org".utf8),format:.csv))}
    func testSSHArguments() throws {let a=try host.arguments();XCTAssertTrue(a.contains("StrictHostKeyChecking=ask"));XCTAssertEqual(a.last,host.address);XCTAssertTrue(a.contains("-tt"));XCTAssertTrue(try host.arguments(sftp:true).contains("-P"));var h=host;h.address="2001:db8::1";XCTAssertEqual(try h.arguments(sftp:true).last,"[2001:db8::1]")}
    func testMissingCredentialsInExport() throws {let data=try Transfer.encode(Workspace(hosts:[host]),format:.json);let json=try XCTUnwrap(JSONSerialization.jsonObject(with:data) as? [String:Any]);let hosts=try XCTUnwrap(json["hosts"] as? [[String:Any]]);XCTAssertNil(hosts.first?["password"]);XCTAssertNil(hosts.first?["privateKey"])}
}
