import XCTest
@testable import PortlaneCore

final class WorkspaceExitRiskTests: XCTestCase {
    func testEmptyAndEndedSessionsDoNotRequireConfirmation() {
        for activities: [WorkspaceExitRisk.Activity] in [[], [.init(phase: .failed), .init(phase: .disconnected)]] {
            XCTAssertFalse(WorkspaceExitRisk(activities).requiresConfirmation)
        }
    }
    func testAllActivePhasesRequireConfirmation() {
        for phase: SessionPhase in [.pending, .opening, .running, .connected] {
            XCTAssertTrue(WorkspaceExitRisk([.init(phase: phase)]).requiresConfirmation)
        }
    }
    func testTransferAndBusyStateAreProtectedEvenAfterTransportFailure() {
        let risk = WorkspaceExitRisk([.init(phase: .failed, busy: true), .init(phase: .disconnected, transferring: true)])
        XCTAssertEqual(risk.sessionCount, 2)
        XCTAssertEqual(risk.transferCount, 1)
        XCTAssertTrue(risk.requiresConfirmation)
        XCTAssertTrue(risk.message.contains("1 file transfer is in progress"))
    }
    func testCountsAcrossPanesWithoutDoubleCountingTransfer() {
        let risk = WorkspaceExitRisk([.init(phase: .running), .init(phase: .connected, busy: true, transferring: true), .init(phase: .disconnected)])
        XCTAssertEqual(risk.sessionCount, 2)
        XCTAssertEqual(risk.transferCount, 1)
    }
}

final class ExitConfirmationGateTests: XCTestCase {
    func testCancelNeverAuthorizesQuitAndCanRetry() {
        var gate = ExitConfirmationGate()
        XCTAssertEqual(gate.request(requiresConfirmation: true, modalAvailable: true), .ask)
        XCTAssertFalse(gate.complete(confirmed: false))
        XCTAssertEqual(gate.request(requiresConfirmation: true, modalAvailable: true), .ask)
    }
    func testRepeatedRequestsDeniedEvenIfRiskChangesDuringPrompt() {
        var gate = ExitConfirmationGate()
        XCTAssertEqual(gate.request(requiresConfirmation: true, modalAvailable: true), .ask)
        XCTAssertEqual(gate.request(requiresConfirmation: true, modalAvailable: true), .deny)
        XCTAssertEqual(gate.request(requiresConfirmation: false, modalAvailable: true), .deny)
        XCTAssertFalse(gate.complete(confirmed: false))
    }
    func testExplicitApprovalConsumedExactlyOnce() {
        var gate = ExitConfirmationGate()
        XCTAssertEqual(gate.request(requiresConfirmation: true, modalAvailable: true), .ask)
        XCTAssertTrue(gate.complete(confirmed: true))
        XCTAssertEqual(gate.request(requiresConfirmation: true, modalAvailable: true), .allow)
        XCTAssertEqual(gate.request(requiresConfirmation: true, modalAvailable: true), .ask)
    }
    func testStaleApprovalIgnoredAndResetRevokesAuthorization() {
        var gate = ExitConfirmationGate()
        XCTAssertFalse(gate.complete(confirmed: true))
        XCTAssertEqual(gate.request(requiresConfirmation: true, modalAvailable: true), .ask)
        XCTAssertTrue(gate.complete(confirmed: true))
        gate.reset()
        XCTAssertEqual(gate.request(requiresConfirmation: true, modalAvailable: true), .ask)
    }
    func testExistingModalDeniesAndIdleQuitRemainsImmediate() {
        var gate = ExitConfirmationGate()
        XCTAssertEqual(gate.request(requiresConfirmation: false, modalAvailable: false), .deny)
        XCTAssertEqual(gate.request(requiresConfirmation: true, modalAvailable: false), .deny)
        XCTAssertEqual(gate.request(requiresConfirmation: false, modalAvailable: true), .allow)
    }
}
