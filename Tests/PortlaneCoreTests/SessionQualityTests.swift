import XCTest
@testable import PortlaneCore

final class SessionQualityTests: XCTestCase {
    func testSSHProcessLaunchIsNotAuthenticatedConnection() {
        XCTAssertEqual(SessionPhase.terminal(started:false,launched:false,ended:false,serial:false,ready:false,failed:false),.pending)
        XCTAssertEqual(SessionPhase.terminal(started:true,launched:false,ended:false,serial:false,ready:false,failed:false),.opening)
        XCTAssertEqual(SessionPhase.terminal(started:true,launched:true,ended:false,serial:false,ready:false,failed:false),.running)
    }
    func testSerialReadyAndTerminalExit() {
        XCTAssertEqual(SessionPhase.terminal(started:true,launched:true,ended:false,serial:true,ready:false,failed:false),.opening)
        XCTAssertEqual(SessionPhase.terminal(started:true,launched:true,ended:false,serial:true,ready:true,failed:false),.connected)
        XCTAssertEqual(SessionPhase.terminal(started:true,launched:true,ended:true,serial:true,ready:false,failed:false),.disconnected)
        XCTAssertEqual(SessionPhase.terminal(started:true,launched:true,ended:true,serial:true,ready:false,failed:true),.failed)
    }
    func testFileSessionPhase() {
        XCTAssertEqual(SessionPhase.files(connected:true,busy:true,failed:false),.connected)
        XCTAssertEqual(SessionPhase.files(connected:false,busy:true,failed:false),.opening)
        XCTAssertEqual(SessionPhase.files(connected:false,busy:false,failed:true),.failed)
        XCTAssertEqual(SessionPhase.files(connected:false,busy:false,failed:false),.disconnected)
    }
    func testOnlyLatestRequestCanPublish() {
        var gate=LatestRequest();let first=gate.begin(), second=gate.begin()
        XCTAssertFalse(gate.accepts(first));XCTAssertTrue(gate.accepts(second))
        gate.invalidate();XCTAssertFalse(gate.accepts(second))
    }
    func testDialogRouteRemainsActiveUntilDismissed() {
        var gate=DialogRouteGate<String>()
        XCTAssertEqual(gate.next(["editor"]),"editor")
        XCTAssertNil(gate.next(["notice","editor"]));XCTAssertEqual(gate.active,"editor")
        XCTAssertNil(gate.next(["notice"]));gate.dismissed()
        XCTAssertEqual(gate.next(["notice"]),"notice");gate.dismissed();XCTAssertNil(gate.next([]))
    }
    func testSessionIDRoundTripAndLegacyLogCompatibility() throws {
        let old=Data("{\"date\":0,\"level\":2,\"event\":\"sshStarted\"}".utf8)
        XCTAssertNil(try JSONDecoder().decode(DiagnosticRecord.self,from:old).sessionID)
        let id=UUID(),record=DiagnosticRecord(level:.info,event:.sshStarted,sessionID:id)
        XCTAssertEqual(try JSONDecoder().decode(DiagnosticRecord.self,from:JSONEncoder().encode(record)),record)
        XCTAssertTrue(DiagnosticReport.line(record).contains(id.uuidString))
    }
    func testWorkspaceSummaryIgnoresTransferCounters() {
        let a=FileSessionSummary(phase:.connected,busy:true,localLoading:false,hasLocalSelection:true,hasRemoteSelection:false,hidden:false,cancelled:false)
        let b=FileSessionSummary(phase:.connected,busy:true,localLoading:false,hasLocalSelection:true,hasRemoteSelection:false,hidden:false,cancelled:false)
        XCTAssertEqual(a,b)
        XCTAssertNotEqual(a,.init(phase:.connected,busy:false,localLoading:false,hasLocalSelection:true,hasRemoteSelection:false,hidden:false,cancelled:false))
        XCTAssertNotEqual(a,.init(phase:.connected,busy:true,localLoading:false,hasLocalSelection:true,hasRemoteSelection:false,hidden:true,cancelled:false))
    }
}
