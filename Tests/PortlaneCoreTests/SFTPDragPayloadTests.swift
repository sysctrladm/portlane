import XCTest
@testable import PortlaneCore

final class SFTPDragPayloadTests: XCTestCase {
    func testBatchAndRoundTrip() throws {
        let session=UUID()
        let rows=["a", "folder", ".hidden"].map { SFTPDragPayload(session:session,remote:false,directory:"/tmp",name:$0) }
        let decoded=try JSONDecoder().decode([SFTPDragPayload].self,from:JSONEncoder().encode(rows))
        XCTAssertEqual(decoded, rows)
        XCTAssertEqual(SFTPDragPayload.names(decoded,session:session,destinationRemote:true,sourceDirectory:"/tmp"),["a","folder",".hidden"])
    }
    func testRejectForeignStaleDuplicateAndUnsafe() {
        let session=UUID()
        func valid(_ rows:[SFTPDragPayload]) -> [String]? { SFTPDragPayload.names(rows,session:session,destinationRemote:true,sourceDirectory:"/tmp") }
        func row(_ name:String,session id:UUID?=nil,remote:Bool=false,dir:String="/tmp") -> SFTPDragPayload { .init(session:id ?? session,remote:remote,directory:dir,name:name) }
        XCTAssertNil(valid([])); XCTAssertNil(valid([row("a"),row("a")]))
        XCTAssertNil(valid([row("a",session:UUID())])); XCTAssertNil(valid([row("a",remote:true)]))
        XCTAssertNil(valid([row("a",dir:"/old")])); XCTAssertNil(valid([row("a"),row("../escape")]))
        XCTAssertNil(valid([row("..")])); XCTAssertNil(valid([row("a\0b")]))
    }
}
