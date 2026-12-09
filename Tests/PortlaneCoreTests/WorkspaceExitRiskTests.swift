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
