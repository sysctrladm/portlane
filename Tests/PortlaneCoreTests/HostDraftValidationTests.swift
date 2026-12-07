import XCTest
@testable import PortlaneCore

final class HostDraftValidationTests: XCTestCase {
    private var valid: PortlaneCore.Host {
        PortlaneCore.Host(name: "Server", address: "server.example.com", username: "admin", authentication: .password)
    }
    func testRequiredFieldsAndWhitespace() throws {
        for key in [\PortlaneCore.Host.name, \PortlaneCore.Host.address, \PortlaneCore.Host.username] {
            var draft = valid
            draft[keyPath: key] = " \n "
            XCTAssertThrowsError(try HostDraftValidation.normalized(draft, portText: "22"))
        }
        var draft = valid
        draft.name = " Server "; draft.address = " server.example.com "; draft.username = " admin "
        XCTAssertEqual(try HostDraftValidation.normalized(draft, portText: "22"), validWithSameID(draft))
    }
    private func validWithSameID(_ draft: PortlaneCore.Host) -> PortlaneCore.Host {
        var expected = valid; expected.id = draft.id; return expected
    }
    func testPortUsesActualVisibleText() throws {
        for invalid in ["", " ", "0", "65536", "-1", "22x", "22.0", "2,222", "999999999999999999999999999999"] {
            XCTAssertThrowsError(try HostDraftValidation.normalized(valid, portText: invalid), "Port: \(invalid)")
        }
        for port in [1, 22, 10022, 65535] {
            XCTAssertEqual(try HostDraftValidation.normalized(valid, portText: String(port)).port, port)
        }
    }
    func testTestConnectionDoesNotRequireDisplayName() throws {
        var draft = valid; draft.name = ""
        XCTAssertThrowsError(try HostDraftValidation.normalized(draft, portText: "22"))
        XCTAssertEqual(try HostDraftValidation.normalized(draft, portText: "22", forTest: true).name, draft.address)
        draft.username = ""
        XCTAssertThrowsError(try HostDraftValidation.normalized(draft, portText: "22", forTest: true))
    }
    func testExplicitKeyRequiresIdentityFile() throws {
        var draft = valid; draft.authentication = .key; draft.identityFile = "   "
        XCTAssertThrowsError(try HostDraftValidation.normalized(draft, portText: "22"))
        draft.identityFile = "~/.ssh/id_ed25519"
        XCTAssertNoThrow(try HostDraftValidation.normalized(draft, portText: "22"))
        draft.authentication = .agent; draft.identityFile = ""
        XCTAssertNoThrow(try HostDraftValidation.normalized(draft, portText: "22"))
    }
    func testOptionalPasswordAndMatchingSavedCredential() throws {
        XCTAssertNoThrow(try HostDraftValidation.validatePasswordForSave(valid, password: "", remember: false, hasMatchingCredential: false))
        XCTAssertThrowsError(try HostDraftValidation.validatePasswordForSave(valid, password: "", remember: true, hasMatchingCredential: false))
        XCTAssertNoThrow(try HostDraftValidation.validatePasswordForSave(valid, password: "", remember: true, hasMatchingCredential: true))
        XCTAssertNoThrow(try HostDraftValidation.validatePasswordForSave(valid, password: "secret", remember: true, hasMatchingCredential: false))
    }
    func testLegacyHostValidationRemainsUnchanged() throws {
        var draft = valid; draft.username = ""
        XCTAssertNoThrow(try draft.validate())
        XCTAssertThrowsError(try HostDraftValidation.normalized(draft, portText: "22"))
    }
}
