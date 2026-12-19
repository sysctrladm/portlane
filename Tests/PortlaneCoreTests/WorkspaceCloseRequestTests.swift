import XCTest
@testable import PortlaneCore

final class WorkspaceCloseRequestTests: XCTestCase {
    func testBulkScopes() {
        let a = UUID(), b = UUID(), c = UUID(), ids = [a,b,c]
        XCTAssertEqual(WorkspaceCloseRequest.Scope.others.targets(anchor: b, orderedIDs: ids), [a,c])
        XCTAssertEqual(WorkspaceCloseRequest.Scope.left.targets(anchor: b, orderedIDs: ids), [a])
        XCTAssertEqual(WorkspaceCloseRequest.Scope.right.targets(anchor: b, orderedIDs: ids), [c])
        XCTAssertTrue(WorkspaceCloseRequest.Scope.left.targets(anchor: a, orderedIDs: ids).isEmpty)
        XCTAssertTrue(WorkspaceCloseRequest.Scope.right.targets(anchor: c, orderedIDs: ids).isEmpty)
        XCTAssertTrue(WorkspaceCloseRequest.Scope.others.targets(anchor: a, orderedIDs: [a]).isEmpty)
    }
    func testBulkConfirmationRejectsChangedTargets() {
        let pane = UUID(), a = UUID(), b = UUID(), c = UUID(), d = UUID()
        let request = WorkspaceCloseRequest(paneID: pane, target: .tabs(anchor: b, scope: .others, sessionIDs: [a,c]))
        XCTAssertTrue(request.matches(paneID: pane, sessionIDs: [a,b,c]))
        XCTAssertFalse(request.matches(paneID: pane, sessionIDs: [a,b,c,d]))
        XCTAssertFalse(request.matches(paneID: pane, sessionIDs: [a,c]))
        XCTAssertFalse(request.matches(paneID: pane, sessionIDs: [a,b,d]))
        XCTAssertFalse(request.matches(paneID: UUID(), sessionIDs: [a,b,c]))
    }
    func testTabRequestCannotRetargetToDifferentPaneOrReplacementSession() {
        let pane = UUID(), session = UUID(), replacement = UUID()
        let request = WorkspaceCloseRequest(paneID: pane, target: .tab(sessionID: session, title: "Production"))
        XCTAssertTrue(request.matches(paneID: pane, sessionIDs: [session, replacement]))
        XCTAssertFalse(request.matches(paneID: UUID(), sessionIDs: [session]))
        XCTAssertFalse(request.matches(paneID: pane, sessionIDs: [replacement]))
        XCTAssertEqual(request.title, "Close Tab")
        XCTAssertTrue(request.message.contains("Production"))
    }
    func testSuccessiveCloseRequestsHaveDifferentIdentities() {
        let pane = UUID(), session = UUID()
        let first = WorkspaceCloseRequest(paneID: pane, target: .tab(sessionID: session, title: "Server"))
        let second = WorkspaceCloseRequest(paneID: pane, target: .tab(sessionID: session, title: "Server"))
        XCTAssertNotEqual(first, second)
        XCTAssertNotEqual(first.id, second.id)
    }
    func testPaneRequestCannotCloseNewlyAddedOrReplacedTabs() {
        let pane = UUID(), a = UUID(), b = UUID(), c = UUID()
        let request = WorkspaceCloseRequest(paneID: pane, target: .pane(sessionIDs: [a, b]))
        XCTAssertTrue(request.matches(paneID: pane, sessionIDs: [b, a]))
        XCTAssertFalse(request.matches(paneID: pane, sessionIDs: [a, b, c]))
        XCTAssertFalse(request.matches(paneID: pane, sessionIDs: [a, c]))
        XCTAssertFalse(request.matches(paneID: pane, sessionIDs: [a]))
        XCTAssertTrue(request.message.contains("2 tabs"))
        XCTAssertEqual(request.title, "Close Pane")
    }
    func testEmptyPaneRequestDoesNotCloseNewSession() {
        let pane = UUID()
        let request = WorkspaceCloseRequest(paneID: pane, target: .pane(sessionIDs: []))
        XCTAssertTrue(request.matches(paneID: pane, sessionIDs: []))
        XCTAssertFalse(request.matches(paneID: pane, sessionIDs: [UUID()]))
    }
    func testCloseInactiveTabKeepsCurrentSelection() {
        let a = UUID(), b = UUID(), c = UUID()
        XCTAssertEqual(WorkspaceCloseRequest.selectionAfterClosing(a, selected: c, orderedIDs: [a, b, c]), c)
    }
    func testClosingSelectedTabSelectsNeighbor() {
        let a = UUID(), b = UUID(), c = UUID()
        XCTAssertEqual(WorkspaceCloseRequest.selectionAfterClosing(b, selected: b, orderedIDs: [a, b, c]), c)
        XCTAssertEqual(WorkspaceCloseRequest.selectionAfterClosing(c, selected: c, orderedIDs: [a, b, c]), b)
        XCTAssertEqual(WorkspaceCloseRequest.selectionAfterClosing(a, selected: a, orderedIDs: [a, b, c]), b)
    }
    func testClosingLastTabClearsSelectionAndStaleRequestChangesNothing() {
        let a = UUID(), b = UUID()
        XCTAssertNil(WorkspaceCloseRequest.selectionAfterClosing(a, selected: a, orderedIDs: [a]))
        XCTAssertEqual(WorkspaceCloseRequest.selectionAfterClosing(b, selected: a, orderedIDs: [a]), a)
    }
}
