import XCTest
@testable import PortlaneCore

final class SingleLineInputTests: XCTestCase {
    func testRejectPreservesSecretsAndPaths() {
        for separator in ["\n", "\r", "\r\n", "\u{2028}", "\u{2029}", "\u{0085}"] {
            XCTAssertNil(SingleLineInput.replacement("a" + separator + "b", policy: .reject))
            XCTAssertEqual(SingleLineInput.replacement("a" + separator + "b", policy: .spaces), "a b")
        }
        XCTAssertEqual(SingleLineInput.replacement(" a b ", policy: .reject), " a b ")
    }
    func testDigits() {
        XCTAssertEqual(SingleLineInput.replacement("22", policy: .digits), "22")
        XCTAssertEqual(SingleLineInput.replacement("", policy: .digits), "")
        XCTAssertNil(SingleLineInput.replacement("2\n2", policy: .digits))
        XCTAssertNil(SingleLineInput.replacement("2a", policy: .digits))
    }
}
