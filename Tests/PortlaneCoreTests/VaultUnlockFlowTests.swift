import XCTest
@testable import PortlaneCore

final class VaultUnlockFlowTests: XCTestCase {
    func testExistingVaultCancellationStopsConnection() {
        XCTAssertThrowsError(try VaultConnectionUnlock.mayUseVault(existed: true, accepted: false)) {
            XCTAssertEqual($0 as? VaultUnlockError, .cancelled)
        }
    }
    func testCreationCancellationAllowsManualConnection() throws {
        XCTAssertFalse(try VaultConnectionUnlock.mayUseVault(existed: false, accepted: false))
    }
    func testSuccessfulUnlockOrCreationAllowsVaultUse() throws {
        XCTAssertTrue(try VaultConnectionUnlock.mayUseVault(existed: true, accepted: true))
        XCTAssertTrue(try VaultConnectionUnlock.mayUseVault(existed: false, accepted: true))
    }
    func testOnlyOneUnlockRequestAtATime() throws {
        var gate = VaultUnlockGate()
        try gate.begin()
        XCTAssertTrue(gate.isActive)
        XCTAssertThrowsError(try gate.begin()) { XCTAssertEqual($0 as? VaultUnlockError, .alreadyInProgress) }
        XCTAssertTrue(gate.isActive)
        gate.end()
        XCTAssertFalse(gate.isActive)
        try gate.begin()
        gate.end()
        XCTAssertFalse(gate.isActive)
    }
}
