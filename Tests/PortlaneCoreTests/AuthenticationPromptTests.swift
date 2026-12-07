import XCTest
@testable import PortlaneCore

final class AuthenticationPromptTests: XCTestCase {
    func testPasswordAndPassphraseAreSecret() {
        XCTAssertEqual(AuthenticationPrompt(prompt: "user@host's password:", hint: ""), .password)
        XCTAssertEqual(AuthenticationPrompt(prompt: "Enter passphrase for key '/tmp/key':", hint: ""), .passphrase)
        XCTAssertTrue(AuthenticationPrompt.password.isSecret)
        XCTAssertTrue(AuthenticationPrompt.passphrase.isSecret)
    }
    func testHostKeyConfirmationTakesPrecedence() {
        XCTAssertEqual(AuthenticationPrompt(prompt: "Are you sure you want to continue connecting (yes/no/[fingerprint])?", hint: ""), .confirmation)
        XCTAssertEqual(AuthenticationPrompt(prompt: "Confirm password change?", hint: "confirm"), .confirmation)
        XCTAssertFalse(AuthenticationPrompt.confirmation.isSecret)
    }
    func testInformationAndUnknownChallenges() {
        XCTAssertEqual(AuthenticationPrompt(prompt: "Server message", hint: "none"), .information)
        XCTAssertEqual(AuthenticationPrompt(prompt: "Verification code:", hint: ""), .response)
        XCTAssertTrue(AuthenticationPrompt.response.isSecret)
        XCTAssertFalse(AuthenticationPrompt.information.isSecret)
    }
    func testSingleLineResponsePreservesExactValue() {
        XCTAssertTrue(AuthenticationPrompt.validResponse("  pass word  "))
        XCTAssertTrue(AuthenticationPrompt.validResponse(""))
        XCTAssertFalse(AuthenticationPrompt.validResponse("a\nb"))
        XCTAssertFalse(AuthenticationPrompt.validResponse("a\rb"))
        XCTAssertFalse(AuthenticationPrompt.validResponse("a\r\nb"))
        XCTAssertFalse(AuthenticationPrompt.validResponse("a\0b"))
    }
}
