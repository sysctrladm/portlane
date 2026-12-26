import Foundation
import XCTest
@testable import PortlaneCore

final class TrustedHostsTests:XCTestCase {
    private func key(_ byte:UInt8)->String {
        let name=Array("ssh-ed25519".utf8)
        return Data([0,0,0,UInt8(name.count)]+name+[0,0,0,32]+Array(repeating:byte,count:32)).base64EncodedString()
    }
    func testKeyAndEndpointValidation() {
        XCTAssertTrue(TrustedHosts.validKey(type:"ssh-ed25519",key:key(1)))
        XCTAssertFalse(TrustedHosts.validKey(type:"ssh-rsa",key:key(1)))
        XCTAssertFalse(TrustedHosts.validKey(type:"ssh-ed25519",key:key(1)+"\n"))
        for endpoint in ["192.0.2.1","server.example","[192.0.2.1]:2222","[2001:db8::1]:2222"]{XCTAssertTrue(TrustedHosts.validEndpoint(endpoint))}
        for endpoint in ["host\n@revoked","host,other","*","-o","host name"]{XCTAssertFalse(TrustedHosts.validEndpoint(endpoint))}
    }
    func testSharedAliasReplacement()throws {
        let input="# comment\nserver,other ssh-ed25519 \(key(1)) comment\nunrelated ssh-ed25519 \(key(2))\n"
        let output=try TrustedHosts.replacing(input,endpoint:"server",matches:[2],type:"ssh-ed25519",key:key(3))
        XCTAssertEqual(output,"# comment\nother ssh-ed25519 \(key(1)) comment\nunrelated ssh-ed25519 \(key(2))\nserver ssh-ed25519 \(key(3))\n")
    }
    func testHashedReplacement()throws {
        let original="|1|old|hash ssh-ed25519 \(key(1))\n|1|unrelated|hash ssh-ed25519 \(key(2))\n"
        let updated=try TrustedHosts.replacing(original,endpoint:"server",matches:[1],type:"ssh-ed25519",key:key(3),storedName:"|1|new|hash")
        XCTAssertEqual(updated,"|1|unrelated|hash ssh-ed25519 \(key(2))\n|1|new|hash ssh-ed25519 \(key(3))\n")
    }
    func testProtectedEntriesCannotBeRemovedOrReplaced()throws {
        for host in ["@revoked server","@cert-authority server","*.example","!server,*.example"] {
            let input="\(host) ssh-ed25519 \(key(1))\n"
            let entry=try XCTUnwrap(TrustedHosts.entries(input).first)
            XCTAssertFalse(entry.editable)
            XCTAssertThrowsError(try TrustedHosts.removing(input,entry:entry))
            XCTAssertThrowsError(try TrustedHosts.replacing(input,endpoint:"server",matches:[1],type:"ssh-ed25519",key:key(2)))
        }
    }
    func testNonstandardPortPreservesDefaultPortAndOtherAlgorithms()throws {
        let input="server ssh-ed25519 \(key(1))\n[server]:2222 ssh-ed25519 \(key(2))\n[server]:2222 ssh-rsa other\n"
        let output=try TrustedHosts.replacing(input,endpoint:"[server]:2222",matches:[2,3],type:"ssh-ed25519",key:key(3))
        XCTAssertEqual(output,"server ssh-ed25519 \(key(1))\n[server]:2222 ssh-rsa other\n[server]:2222 ssh-ed25519 \(key(3))\n")
    }
    func testRotationRetiresAllAlgorithmsOnlyForEndpoint() throws {
        let input="server,alias ssh-rsa oldRSA comment\nserver ssh-ed25519 \(key(1))\n[server]:2222 ssh-ed25519 \(key(2))\nother ssh-rsa otherRSA\n"
        let output=try TrustedHosts.replacing(input,endpoint:"server",matches:[1,2],type:"ssh-ed25519",key:key(3),retireAllAlgorithms:true)
        XCTAssertEqual(output,"alias ssh-rsa oldRSA comment\n[server]:2222 ssh-ed25519 \(key(2))\nother ssh-rsa otherRSA\nserver ssh-ed25519 \(key(3))\n")
    }
    func testRotationRejectsProtectedOtherAlgorithm() throws {
        let input="@revoked server ssh-rsa oldRSA\nserver ssh-ed25519 \(key(1))\n"
        XCTAssertThrowsError(try TrustedHosts.replacing(input,endpoint:"server",matches:[1,2],type:"ssh-ed25519",key:key(3),retireAllAlgorithms:true))
    }
    func testMatchingLinesAndStaleEntry()throws {
        XCTAssertEqual(TrustedHosts.matchingLines("# Host server found: line 70\nkey\n# Host server found: line 71\nkey\n"),[70,71])
        let entry=try XCTUnwrap(TrustedHosts.entries("server ssh-ed25519 \(key(1))").first)
        XCTAssertThrowsError(try TrustedHosts.removing("server ssh-ed25519 \(key(2))",entry:entry))
        XCTAssertEqual(try TrustedHosts.removing("server ssh-ed25519 \(key(1))",entry:entry),"")
    }
    func testWaitStatus() {
        XCTAssertEqual(TrustedHosts.exitStatus(65280),255)
        XCTAssertEqual(TrustedHosts.exitStatus(256),1)
        XCTAssertEqual(TrustedHosts.exitStatus(0),0)
        XCTAssertEqual(TrustedHosts.exitStatus(15),143)
        XCTAssertNil(TrustedHosts.exitStatus(nil))
    }
}
