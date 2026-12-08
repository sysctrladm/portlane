import XCTest
@testable import PortlaneCore

final class PasswordAcceptanceTests:XCTestCase {
    func testRejectedPasswordDoesNotCommit(){var pending=PasswordAcceptance();pending.attempt("wrong",save:true);pending.cancel();XCTAssertNil(pending.authenticated())}
    func testSuccessfulRetryCommitsOnlyLatest(){var pending=PasswordAcceptance();pending.attempt("wrong",save:true);pending.attempt(nil,save:false);pending.attempt("correct",save:true);XCTAssertEqual(pending.authenticated(),"correct");XCTAssertNil(pending.authenticated())}
    func testOptOutClearsCandidate(){var pending=PasswordAcceptance();pending.attempt("wrong",save:true);pending.attempt("correct",save:false);XCTAssertNil(pending.authenticated())}
    func testInvalidPasswordNeverCommitted(){for value in ["", "hello\nworld", "abc\0def", String(repeating:"x",count:4097)]{var pending=PasswordAcceptance();pending.attempt(value,save:true);XCTAssertNil(pending.authenticated())}}
    func testNoPromptNoCredential(){var pending=PasswordAcceptance();XCTAssertNil(pending.authenticated())}
    func testRememberPreferenceRoundtrip()throws {var h=PortlaneCore.Host(name:"Test",address:"example.org",username:"user",authentication:.password);h.rememberPassword=false;let w=Workspace(hosts:[h]);for format in [HostFormat.json,.csv]{let result=try Transfer.decode(Transfer.encode(w,format:format),format:format);XCTAssertEqual(result.hosts.first?.rememberPassword,false)}}
}
#if os(macOS)
import CryptoKit
final class VaultCryptoTests:XCTestCase {
    let password="correct horse battery staple"
    func testCreateUnlockAndWrongPassword()throws {
        let key=SymmetricKey(size:.bits256);let record=try VaultCrypto.encryptPassword("host-secret",account:"host1",key:key)
        let e=try VaultCrypto.create(password:password,key:key,records:["host1":record]);let encoded=try VaultCrypto.encode(e)
        XCTAssertFalse(String(decoding:encoded,as:UTF8.self).contains("host-secret"));XCTAssertFalse(String(decoding:encoded,as:UTF8.self).contains(password))
        let decoded=try VaultCrypto.decode(encoded),unlocked=try VaultCrypto.unlock(decoded,password:password),index=try VaultCrypto.index(decoded,key:unlocked)
        XCTAssertEqual(try VaultCrypto.decryptPassword(XCTUnwrap(index["host1"]),account:"host1",key:unlocked),"host-secret")
        XCTAssertThrowsError(try VaultCrypto.unlock(decoded,password:"incorrect password"))
    }
    func testTamperingAndAccountBinding()throws {
        let key=SymmetricKey(size:.bits256),data=try VaultCrypto.encryptPassword("secret",account:"first",key:key)
        XCTAssertThrowsError(try VaultCrypto.decryptPassword(data,account:"second",key:key));var damaged=data;damaged[damaged.count-1]^=1;XCTAssertThrowsError(try VaultCrypto.decryptPassword(damaged,account:"first",key:key))
        XCTAssertNotEqual(data,try VaultCrypto.encryptPassword("secret",account:"first",key:key))
        var e=try VaultCrypto.create(password:password,key:key,records:["first":data]);e.encryptedIndex[e.encryptedIndex.count-1]^=1;XCTAssertThrowsError(try VaultCrypto.index(e,key:key))
    }
    func testRejectUnsupportedKDFAndShortMaster()throws {XCTAssertThrowsError(try VaultCrypto.create(password:"too short"));var e=try VaultCrypto.create(password:password);e.rounds=Int.max;XCTAssertThrowsError(try VaultCrypto.decode(VaultCrypto.encode(e)))}
    func testPasswordRotation()throws {let old=SymmetricKey(size:.bits256),new=SymmetricKey(size:.bits256);let data=try VaultCrypto.encryptPassword("secret",account:"a",key:old);let next=try VaultCrypto.encryptPassword(VaultCrypto.decryptPassword(data,account:"a",key:old),account:"a",key:new);let e=try VaultCrypto.create(password:"new master password",key:new,records:["a":next]);XCTAssertThrowsError(try VaultCrypto.decryptPassword(next,account:"a",key:old));XCTAssertThrowsError(try VaultCrypto.unlock(e,password:password));let k=try VaultCrypto.unlock(e,password:"new master password");XCTAssertEqual(try VaultCrypto.decryptPassword(next,account:"a",key:k),"secret")}
}
#endif
