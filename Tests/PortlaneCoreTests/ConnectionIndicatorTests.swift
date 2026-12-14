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
    func testOriginalCompactGeometry() {
        XCTAssertEqual(ConnectionIndicator.diameter, 6)
        XCTAssertEqual(ConnectionIndicator.diameter, InterfaceGlyph.connectionStatusDiameter)
    }
}
