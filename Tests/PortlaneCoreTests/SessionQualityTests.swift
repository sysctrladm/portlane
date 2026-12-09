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
    func testSFTPAutoStartIsSingleUseAndReconnectRequiresTerminalPhase() {
        var lifecycle=SFTPConnectionLifecycle()
        XCTAssertEqual(lifecycle.phase,.pending)
        XCTAssertFalse(lifecycle.reconnectAvailable)
        XCTAssertFalse(lifecycle.ready())
        XCTAssertTrue(lifecycle.begin())
        XCTAssertEqual(lifecycle.phase,.opening)
        XCTAssertFalse(lifecycle.begin())
        XCTAssertFalse(lifecycle.reconnectAvailable)
        XCTAssertTrue(lifecycle.ready())
        XCTAssertTrue(lifecycle.connected)
        XCTAssertFalse(lifecycle.reconnectAvailable)
        lifecycle.end()
        XCTAssertEqual(lifecycle.phase,.disconnected)
        XCTAssertTrue(lifecycle.reconnectAvailable)
        XCTAssertFalse(lifecycle.connected)
        XCTAssertFalse(lifecycle.begin())
        XCTAssertFalse(lifecycle.ready())
    }
    func testSFTPFailureAndCloseBeforeLaunchCannotAutoRestart() {
        var failed=SFTPConnectionLifecycle()
        XCTAssertTrue(failed.begin())
        failed.end(failed:true)
        XCTAssertEqual(failed.phase,.failed)
        XCTAssertTrue(failed.reconnectAvailable)
        XCTAssertFalse(failed.begin())
        XCTAssertFalse(failed.ready())
        var closed=SFTPConnectionLifecycle()
        closed.end()
        XCTAssertFalse(closed.begin())
        XCTAssertFalse(closed.ready())
        var replacement=SFTPConnectionLifecycle()
        XCTAssertTrue(replacement.begin())
        XCTAssertTrue(replacement.ready())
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
    func testIndependentFileVisibilityAndSourceFiltering() {
        var visibility = SFTPFileVisibility()
        XCTAssertFalse(visibility.permits(".part", remote: false))
        XCTAssertFalse(visibility.permits(".part", remote: true))
        visibility.toggle(remote: false)
        XCTAssertTrue(visibility.permits(".part", remote: false))
        XCTAssertFalse(visibility.permits(".part", remote: true))
        visibility.toggle(remote: true)
        visibility.toggle(remote: false)
        XCTAssertFalse(visibility.permits(".part", remote: false))
        XCTAssertTrue(visibility.permits(".part", remote: true))
        XCTAssertTrue(visibility.permits("file.txt", remote: false))
        XCTAssertTrue(visibility.permits("file.txt", remote: true))
        let snapshot = visibility
        visibility.toggle(remote: true)
        XCTAssertTrue(snapshot.remote)
        XCTAssertFalse(visibility.remote)
    }
    func testGlobalHiddenShortcutFromMixedState() {
        for initial in [SFTPFileVisibility(), .init(local: true), .init(remote: true), .init(local: true, remote: true)] {
            var visibility = initial
            visibility.toggleBoth()
            XCTAssertEqual(visibility.local, !initial.bothVisible)
            XCTAssertEqual(visibility.remote, !initial.bothVisible)
            visibility.toggleBoth()
            XCTAssertEqual(visibility.local, initial.bothVisible)
            XCTAssertEqual(visibility.remote, initial.bothVisible)
        }
    }
    func testWorkspaceSummaryIgnoresTransferCounters() {
        let a=FileSessionSummary(phase:.connected,busy:true,localLoading:false,hasLocalSelection:true,hasRemoteSelection:false,visibility:.init(),cancelled:false)
        let b=FileSessionSummary(phase:.connected,busy:true,localLoading:false,hasLocalSelection:true,hasRemoteSelection:false,visibility:.init(),cancelled:false)
        XCTAssertEqual(a,b)
        XCTAssertNotEqual(a,.init(phase:.connected,busy:false,localLoading:false,hasLocalSelection:true,hasRemoteSelection:false,visibility:.init(),cancelled:false))
        XCTAssertNotEqual(a,.init(phase:.connected,busy:true,localLoading:false,hasLocalSelection:true,hasRemoteSelection:false,visibility:.init(local:true),cancelled:false))
        XCTAssertNotEqual(a,.init(phase:.connected,busy:true,localLoading:false,hasLocalSelection:true,hasRemoteSelection:false,visibility:.init(remote:true),cancelled:false))
    }
}
