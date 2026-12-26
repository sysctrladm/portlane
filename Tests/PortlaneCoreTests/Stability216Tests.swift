import XCTest
@testable import PortlaneCore

final class Stability216Tests:XCTestCase {
    private func directory(_ body:(URL)throws->Void)throws {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:url,withIntermediateDirectories:false)
        defer{try? FileManager.default.removeItem(at:url)}
        try body(url)
    }
    func testStorageLockRejectsSecondWriter()throws {
        try directory{url in
            var lock:StorageLock?=try StorageLock(directory:url)
            XCTAssertNotNil(lock);XCTAssertThrowsError(try StorageLock(directory:url))
            lock=nil;XCTAssertNoThrow(try StorageLock(directory:url))
        }
    }
    func testStorageLockDoesNotFollowSymlink()throws {
        try directory{url in
            let target=url.appendingPathComponent("target")
            try Data("keep".utf8).write(to:target)
            try FileManager.default.createSymbolicLink(at:url.appendingPathComponent(".workspace.lock"),withDestinationURL:target)
            XCTAssertThrowsError(try StorageLock(directory:url));XCTAssertEqual(try Data(contentsOf:target),Data("keep".utf8))
        }
    }
    func testCommitDoesNotWriteAfterActiveCommit()throws {
        try directory{url in
            let active=url.appendingPathComponent("active"),backup=url.appendingPathComponent("backup")
            var order:[URL]=[]
            try VaultCommit.write(active:active,backup:backup,next:Data([2]),recovery:Data([3]),writer:{data,path in order.append(path);try PrivateFile.write(data,to:path)})
            XCTAssertEqual(order,[backup,active]);XCTAssertEqual(try Data(contentsOf:active),Data([2]));XCTAssertEqual(try Data(contentsOf:backup),Data([3]))
        }
    }
    func testBackupFailureDoesNotReplaceActive()throws {
        try directory{url in
            let active=url.appendingPathComponent("active"),backup=url.appendingPathComponent("backup")
            try Data([1]).write(to:active)
            XCTAssertThrowsError(try VaultCommit.write(active:active,backup:backup,next:Data([2]),recovery:Data([2]),writer:{_,_ in throw HostError.invalid("failure")}))
            XCTAssertEqual(try Data(contentsOf:active),Data([1]))
        }
    }
    func testActiveWriteFailureKeepsOriginal()throws {
        try directory{url in
            let active=url.appendingPathComponent("active"),backup=url.appendingPathComponent("backup")
            try Data([1]).write(to:active)
            XCTAssertThrowsError(try VaultCommit.write(active:active,backup:backup,next:Data([2]),recovery:Data([2]),writer:{data,path in if path==active{throw HostError.invalid("failure")};try PrivateFile.write(data,to:path)}))
            XCTAssertEqual(try Data(contentsOf:active),Data([1]))
        }
    }
    func testRestoreAuthorizationOrder()throws {
        var order:[String]=[]
        XCTAssertThrowsError(try VaultCommit.authorizeRestore(existing:true,verifyCurrent:{order.append("current");throw HostError.invalid("wrong")},verifyBackup:{order.append("backup")}))
        XCTAssertEqual(order,["current"])
        order=[];try VaultCommit.authorizeRestore(existing:false,verifyCurrent:{XCTFail()},verifyBackup:{order.append("backup")});XCTAssertEqual(order,["backup"])
    }
    func testPinnedDirectoryRejectsSymlinkAndSurvivesRename()throws {
        try directory{url in
            let root=try TransferDirectory(root:url),folder=try root.child("source",create:true)
            let file=try folder.createTemporary("file");try file.write(contentsOf:Data([7]));try file.close()
            let old=url.appendingPathComponent("source"),moved=url.appendingPathComponent("moved")
            try FileManager.default.moveItem(at:old,to:moved)
            try FileManager.default.createSymbolicLink(at:old,withDestinationURL:url)
            XCTAssertThrowsError(try root.child("source"));XCTAssertEqual(try folder.entries().map(\.name),["file"])
            let reader=try folder.openFile("file");defer{try? reader.close()};XCTAssertEqual(try reader.readToEnd(),Data([7]))
        }
    }
    func testExclusivePublishDoesNotOverwrite()throws {
        try directory{url in
            let root=try TransferDirectory(root:url),temp=try root.createTemporary("temp");try temp.write(contentsOf:Data([2]));try temp.close()
            try Data([1]).write(to:url.appendingPathComponent("existing"))
            XCTAssertThrowsError(try root.publish("temp",to:"existing"));XCTAssertEqual(try Data(contentsOf:url.appendingPathComponent("existing")),Data([1]))
            try root.publish("temp",to:"new");root.removeTemporary("temp");XCTAssertEqual(try Data(contentsOf:url.appendingPathComponent("new")),Data([2]))
        }
    }
    func testApprovedReplacementAndChangedDestination()throws {
        try directory{url in
            let root=try TransferDirectory(root:url)
            let target=url.appendingPathComponent("existing")
            try Data([1]).write(to:target)
            let original=try XCTUnwrap(root.entry("existing"))
            let temp=try root.createTemporary("temp");try temp.write(contentsOf:Data([2]));try temp.close()
            try Data([3,4]).write(to:target)
            XCTAssertThrowsError(try root.publish("temp",to:"existing",replacing:original))
            XCTAssertEqual(try Data(contentsOf:target),Data([3,4]))
            try root.publish("temp",to:"existing",replacing:XCTUnwrap(root.entry("existing")))
            XCTAssertEqual(try Data(contentsOf:target),Data([2]))
        }
    }
    func testProgressMonotonicAndThrottled() {
        var meter=TransferProgress()
        XCTAssertEqual(meter.update(completed:0,total:2,fileFraction:0.8,now:1),0.4)
        XCTAssertNil(meter.update(completed:0,total:2,fileFraction:0.9,now:1.01))
        XCTAssertEqual(meter.update(completed:0,total:2,fileFraction:0,now:2),0.4)
        XCTAssertEqual(meter.update(completed:2,total:2,fileFraction:0,now:2,force:true),1)
    }
    func testReconnectUsesLatestHostAndRejectsDeletedProfile()throws {
        let previous=Host(name:"Old",address:"192.0.2.1",username:"admin")
        var updated=previous;updated.address="192.0.2.2";updated.username="operator"
        XCTAssertEqual(try ReconnectPolicy.resolve(previous,wasSaved:true,workspace:Workspace(hosts:[updated])),updated)
        XCTAssertThrowsError(try ReconnectPolicy.resolve(previous,wasSaved:true,workspace:Workspace()))
        XCTAssertEqual(try ReconnectPolicy.resolve(previous,wasSaved:false,workspace:Workspace()),previous)
        XCTAssertNil(try ReconnectPolicy.resolve(nil,wasSaved:false,workspace:Workspace()))
    }
    func testChangedEndpointAndDisabledCredentialPruning() {
        let old=Host(name:"Test",address:"192.0.2.1",username:"admin",authentication:.password)
        var changed=old;changed.address="192.0.2.2"
        XCTAssertFalse(CredentialLifecycle.retain(account:old.credentialAccount,live:[old.id:changed.credentialAccount]))
        XCTAssertTrue(CredentialLifecycle.retain(account:changed.credentialAccount,live:[old.id:changed.credentialAccount]))
        XCTAssertFalse(CredentialLifecycle.retain(account:old.credentialAccount,live:[old.id:""]))
        XCTAssertTrue(CredentialLifecycle.retain(account:old.credentialAccount,live:[:]))
    }
    func testActiveWriteFailureRestoresBackup()throws {
        try directory{url in
            let active=url.appendingPathComponent("active"),backup=url.appendingPathComponent("backup")
            try Data([1]).write(to:active)
            XCTAssertThrowsError(try VaultCommit.write(active:active,backup:backup,next:Data([2]),recovery:Data([2]),rollback:Data([1]),writer:{data,path in if path==active{throw HostError.invalid("failure")};try PrivateFile.write(data,to:path)}))
            XCTAssertEqual(try Data(contentsOf:active),Data([1]));XCTAssertEqual(try Data(contentsOf:backup),Data([1]))
        }
    }
}
