import XCTest
@testable import PortlaneCore

final class SoftwareUpdateTests: XCTestCase {
    func testPresentationOrigins() {
        for origin in [UpdateCheckOrigin.startup, .settings, .applicationMenu] {
            XCTAssertEqual(origin.showsNotice(available: true, skipped: false), origin == .startup)
            XCTAssertFalse(origin.showsNotice(available: false, skipped: false))
            XCTAssertFalse(origin.showsNotice(available: true, skipped: true))
            XCTAssertEqual(origin.showsDetails, origin == .applicationMenu)
        }
        XCTAssertEqual(UpdateCheckOrigin.startup.merging(.settings), .settings)
        XCTAssertEqual(UpdateCheckOrigin.settings.merging(.startup), .settings)
        XCTAssertEqual(UpdateCheckOrigin.settings.merging(.applicationMenu), .applicationMenu)
        XCTAssertEqual(UpdateCheckOrigin.applicationMenu.merging(.settings), .settings)
    }
    func testNumericVersions() {
        XCTAssertLessThan(UpdateVersion("v0.3.9")!, UpdateVersion("0.3.44")!)
        XCTAssertEqual(UpdateVersion("v0.3.44"), UpdateVersion("0.3.44"))
        for invalid in ["v0.3.44-beta", "0.3", "0..44", "../0.3.44", "0.3.-1"] { XCTAssertNil(UpdateVersion(invalid)) }
    }
    func testReleaseDownload() throws {
        let json = """
        {"tag_name":"v0.3.44","body":"Notes","draft":false,"prerelease":false,"assets":[{"name":"Portlane-Universal.dmg","state":"uploaded","size":42}]}
        """
        func decode(_ text: String) throws -> SoftwareRelease { try JSONDecoder().decode(SoftwareRelease.self, from: Data(text.utf8)) }
        XCTAssertEqual(try decode(json).releaseNotesURL?.absoluteString, "https://github.com/sysctrladm/portlane/releases/tag/v0.3.44")
        XCTAssertEqual(try decode(json).changelogURL(installed: "0.3.42")?.absoluteString, "https://github.com/sysctrladm/portlane/compare/v0.3.42...v0.3.44")
        XCTAssertNil(try decode(json).changelogURL(installed: "../0.3.42"))
        XCTAssertNil(try decode(json).changelogURL(installed: "0.3.44"))
        XCTAssertEqual(try decode(json).downloadURL?.absoluteString, "https://github.com/sysctrladm/portlane/releases/download/v0.3.44/Portlane-Universal.dmg")
        XCTAssertNil(try decode(json.replacingOccurrences(of: "\"draft\":false", with: "\"draft\":true")).downloadURL)
        XCTAssertNil(try decode(json.replacingOccurrences(of: "\"prerelease\":false", with: "\"prerelease\":true")).downloadURL)
        XCTAssertNil(try decode(json.replacingOccurrences(of: "\"size\":42", with: "\"size\":0")).downloadURL)
    }
}
