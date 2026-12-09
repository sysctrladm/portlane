import XCTest
@testable import PortlaneCore

final class SFTPNoticeTests: XCTestCase {
    func testDurations() {
        for kind:SFTPNoticeKind in [.uploaded,.downloaded,.renamed,.createdFolder,.deleted] {
            let notice=SFTPTransientNotice(kind:kind,now:10)
            XCTAssertEqual(notice.remaining(at:14),1)
            XCTAssertEqual(notice.remaining(at:15),0)
        }
        let cancelled=SFTPTransientNotice(kind:.cancelled,detail:"partial files",now:10)
        XCTAssertEqual(cancelled.remaining(at:15),3)
        XCTAssertEqual(cancelled.remaining(at:18),0)
        XCTAssertEqual(cancelled.detail,"partial files")
    }
    func testPauseAndResumeDoNotResetCountdown() {
        var notice=SFTPTransientNotice(kind:.cancelled,now:100)
        let id=notice.id
        notice.setPaused(true,now:103)
        XCTAssertEqual(notice.remaining(at:200),5)
        notice.setPaused(true,now:201)
        notice.setPaused(false,now:210)
        XCTAssertEqual(notice.remaining(at:213),2)
        notice.setPaused(false,now:214)
        XCTAssertEqual(notice.remaining(at:215),0)
        XCTAssertEqual(notice.id,id)
    }
    func testNewNoticeHasIndependentIdentityAndDeadline() {
        let a=SFTPTransientNotice(kind:.uploaded,now:10), b=SFTPTransientNotice(kind:.uploaded,now:14)
        XCTAssertNotEqual(a.id,b.id);XCTAssertEqual(a.remaining(at:15),0);XCTAssertEqual(b.remaining(at:15),4)
    }
}
