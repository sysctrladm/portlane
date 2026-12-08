import XCTest
@testable import PortlaneCore

final class PendingHostPasswordsTests: XCTestCase {
    func testSingleUseAndAccountBinding() throws {
        var cache = PendingHostPasswords()
        try cache.stage("draft", for: "a", now: 0)
        XCTAssertNil(cache.take(for: "b", now: 1))
        XCTAssertEqual(cache.take(for: "a", now: 1), "draft")
        XCTAssertNil(cache.take(for: "a", now: 2))
    }
    func testNewDraftTakesPriority() throws {
        var cache = PendingHostPasswords()
        try cache.stage("old", for: "a", now: 0)
        try cache.stage("new", for: "a", now: 1)
        XCTAssertEqual(cache.take(for: "a", now: 2), "new")
    }
    func testExpiresAtDeadline() throws {
        var cache = PendingHostPasswords()
        try cache.stage("draft", for: "a", now: 10)
        XCTAssertNil(cache.take(for: "a", now: 10 + PendingHostPasswords.lifetime))
    }
    func testRetainRemoveAndClear() throws {
        var cache = PendingHostPasswords()
        for account in ["a", "b", "c", "d"] { try cache.stage("draft", for: account, now: 0) }
        cache.retain(accounts: ["b", "c", "d"])
        XCTAssertNil(cache.take(for: "a", now: 1))
        cache.remove("b")
        XCTAssertNil(cache.take(for: "b", now: 1))
        XCTAssertEqual(cache.take(for: "c", now: 1), "draft")
        cache.clear()
        XCTAssertNil(cache.take(for: "d", now: 1))
    }
    func testInvalidDraftCannotReplaceValidDraft() throws {
        var cache = PendingHostPasswords()
        try cache.stage("valid", for: "a", now: 0)
        for bad in ["", "bad\nline", "bad\rline", "bad\0nul", String(repeating:"a",count:4097)] {
            XCTAssertThrowsError(try cache.stage(bad, for: "a", now: 1))
        }
        XCTAssertEqual(cache.take(for: "a", now: 2), "valid")
    }
    func testEndpointChangesInvalidateDraft() throws {
        var host = Host(name:"Router",address:"192.0.2.1",username:"admin",authentication:.password)
        let original = host.credentialAccount
        var cache = PendingHostPasswords()
        try cache.stage("draft",for:original,now:0)
        host.port = 2222
        cache.retain(accounts:[host.credentialAccount])
        XCTAssertNil(cache.take(for:host.credentialAccount,now:1))
        XCTAssertNil(cache.take(for:original,now:1))
    }
}
