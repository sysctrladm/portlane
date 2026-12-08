import XCTest
@testable import PortlaneCore

final class VaultJournalTests:XCTestCase {
    private func withFiles(_ body:(URL,URL,URL)throws->Void)throws {
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:false)
        defer{try? FileManager.default.removeItem(at:dir)}
        try body(dir.appendingPathComponent("active"),dir.appendingPathComponent("backup"),dir.appendingPathComponent(VaultJournal.markerName))
    }
    func testInterruptedBeforeCommitRecoversOldActive()throws {
        try withFiles{active,backup,marker in
            try PrivateFile.write(Data([1]),to:active);try PrivateFile.write(Data([1]),to:backup)
            XCTAssertThrowsError(try VaultJournal.commit(active:active,backup:backup,marker:marker,next:Data([2]),recovery:Data([3]),writer:{data,url in if url==active{throw HostError.invalid("simulated")};try PrivateFile.write(data,to:url)}))
            XCTAssertTrue(FileManager.default.fileExists(atPath:marker.path))
            try VaultJournal.recover(active:active,backup:backup,marker:marker,recovery:{try Data(contentsOf:$0)})
            XCTAssertEqual(try Data(contentsOf:backup),Data([1]));XCTAssertFalse(FileManager.default.fileExists(atPath:marker.path))
        }
    }
    func testInterruptedAfterCommitRecoversNewActive()throws {
        try withFiles{active,backup,marker in
            try PrivateFile.write(Data([1]),to:active);try PrivateFile.write(Data([1]),to:backup)
            XCTAssertFalse(try VaultJournal.commit(active:active,backup:backup,marker:marker,next:Data([2]),recovery:Data([3]),writer:{data,url in if url==backup{throw HostError.invalid("simulated")};try PrivateFile.write(data,to:url)}))
            XCTAssertEqual(try Data(contentsOf:active),Data([2]))
            try VaultJournal.recover(active:active,backup:backup,marker:marker,recovery:{XCTAssertEqual(try Data(contentsOf:$0),Data([2]));return Data([3])})
            XCTAssertEqual(try Data(contentsOf:backup),Data([3]));XCTAssertFalse(FileManager.default.fileExists(atPath:marker.path))
        }
    }
    func testUnauthenticatedActiveCannotReplaceBackup()throws {
        try withFiles{active,backup,marker in
            try PrivateFile.write(Data([2]),to:active);try PrivateFile.write(Data([1]),to:backup);try PrivateFile.write(Data([0]),to:marker)
            XCTAssertThrowsError(try VaultJournal.recover(active:active,backup:backup,marker:marker,recovery:{_ in throw HostError.invalid("Authentication failed")}))
            XCTAssertEqual(try Data(contentsOf:backup),Data([1]));XCTAssertTrue(FileManager.default.fileExists(atPath:marker.path))
        }
    }
    func testMissingActiveNeverRestoredFromBackup()throws {
        try withFiles{active,backup,marker in
            try PrivateFile.write(Data([1]),to:backup);try PrivateFile.write(Data([0]),to:marker)
            XCTAssertThrowsError(try VaultJournal.recover(active:active,backup:backup,marker:marker,recovery:{_ in XCTFail();return Data()}))
            XCTAssertFalse(FileManager.default.fileExists(atPath:active.path));XCTAssertTrue(FileManager.default.fileExists(atPath:marker.path))
        }
    }
    func testInterruptedCreationCanRetry()throws {
        try withFiles{active,backup,marker in
            try PrivateFile.write(Data([0]),to:marker)
            try VaultJournal.recover(active:active,backup:backup,marker:marker,recovery:{_ in XCTFail();return Data()})
            XCTAssertTrue(try VaultJournal.commit(active:active,backup:backup,marker:marker,next:Data([2]),recovery:Data([3])))
            XCTAssertEqual(try Data(contentsOf:backup),Data([3]))
        }
    }
    func testSymlinkMarkerRejected()throws {
        try withFiles{active,backup,marker in
            try PrivateFile.write(Data([1]),to:active);try FileManager.default.createSymbolicLink(at:marker,withDestinationURL:active)
            XCTAssertThrowsError(try VaultJournal.recover(active:active,backup:backup,marker:marker,recovery:{_ in XCTFail();return Data()}))
            XCTAssertEqual(try Data(contentsOf:active),Data([1]))
        }
    }
    func testDeferredCleanupOnlyExplicitOrObsolete()throws {
        let host=Host(name:"Test",address:"example.org",username:"user",authentication:.password)
        var changed=host;changed.address="new.example.org"
        let account=host.credentialAccount
        XCTAssertFalse(DeferredCredentialCleanup.retain(account:account,live:[:],pending:[account]))
        XCTAssertTrue(DeferredCredentialCleanup.retain(account:account,live:[host.id:account],pending:[account]))
        XCTAssertTrue(DeferredCredentialCleanup.retain(account:account,live:[:],pending:[]))
        XCTAssertFalse(DeferredCredentialCleanup.retain(account:account,live:[host.id:changed.credentialAccount],pending:[]))
        try withFiles{active,_,_ in
            try DeferredCredentialCleanup.write([account],to:active)
            XCTAssertEqual(try DeferredCredentialCleanup.read(active),[account])
            XCTAssertThrowsError(try DeferredCredentialCleanup.write(["invalid"],to:active))
        }
    }
}
