import XCTest
@testable import PortlaneCore

final class ConnectionIndicatorTests: XCTestCase {
    func testReadinessAndReconnect() {
        XCTAssertEqual(ConnectionIndicator(phase: .running, reconnecting: false), .running)
        XCTAssertEqual(ConnectionIndicator(phase: .opening, reconnecting: false), .connecting)
        XCTAssertEqual(ConnectionIndicator(phase: .pending, reconnecting: true), .reconnecting)
        XCTAssertEqual(ConnectionIndicator(phase: .connected, reconnecting: true), .connected)
        XCTAssertEqual(ConnectionIndicator(phase: .failed, reconnecting: true), .failed)
        XCTAssertEqual(ConnectionIndicator(phase: .disconnected, reconnecting: true), .disconnected)
    }
    func testAggregateMultipleSessions() {
        XCTAssertEqual(ConnectionIndicator.aggregate([]), .disconnected)
        XCTAssertEqual(ConnectionIndicator.aggregate([.failed, .connected, .reconnecting]), .connected)
        XCTAssertEqual(ConnectionIndicator.aggregate([.failed, .connecting, .reconnecting]), .reconnecting)
        XCTAssertEqual(ConnectionIndicator.aggregate([.failed, .connecting]), .connecting)
        XCTAssertEqual(ConnectionIndicator.aggregate([.failed, .running]), .running)
        XCTAssertEqual(ConnectionIndicator.aggregate([.failed, .disconnected]), .failed)
    }
    func testPulsePolicyAndGeometry() {
        XCTAssertEqual(ConnectionIndicator.connected.pulsePeriod, 2.8)
        XCTAssertEqual(ConnectionIndicator.connecting.pulsePeriod, 1.4)
        XCTAssertEqual(ConnectionIndicator.reconnecting.pulsePeriod, 1.4)
        for status: ConnectionIndicator in [.failed, .disconnected, .running] { XCTAssertNil(status.pulsePeriod) }
        XCTAssertLessThanOrEqual(ConnectionIndicator.diameter * 2.8, ConnectionIndicator.slot)
        XCTAssertLessThanOrEqual(ConnectionIndicator.slot, WorkspaceToolbarLayout.rowHeight)
    }
}
