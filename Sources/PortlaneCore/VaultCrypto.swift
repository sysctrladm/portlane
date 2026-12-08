#if os(macOS)
import Foundation
import CryptoKit
import Security
import CPortlaneVault

/// Versioned authenticated container. Only encrypted record values are retained
/// in the unlocked index. The password-derived key wraps a random vault key.
public struct VaultEnvelope: Codable {
    public struct Biometric: Codable {
        public let privateKey: Data
        public let ephemeralPublicKey: Data
        public let wrappedKey: Data
        public init(privateKey:Data, ephemeralPublicKey:Data, wrappedKey:Data) {
            self.privateKey=privateKey;self.ephemeralPublicKey=ephemeralPublicKey;self.wrappedKey=wrappedKey
        }
    }
    public var version = 1
    public var kdf = "PBKDF2-HMAC-SHA256"
    public var rounds = 1_000_000
    public var salt: Data
    public var wrappedKey: Data
    public var encryptedIndex: Data
    public var biometric: Biometric?
}
public enum VaultCrypto {
    public static let maxBytes = 64*1024*1024
    private static let wrapAAD=Data("Portlane vault v1 password key".utf8)
    private static let indexAAD=Data("Portlane vault v1 index".utf8)
    public static func random(_ count:Int)throws->Data {
        guard (1...1024).contains(count) else {throw HostError.invalid("Invalid random byte count.")}
        var bytes=Data(count:count)
        guard bytes.withUnsafeMutableBytes({SecRandomCopyBytes(kSecRandomDefault,count,$0.baseAddress!)}) == errSecSuccess else {throw HostError.invalid("Secure random generation failed.")}
        return bytes
    }
    public static func validMaster(_ password:String)->Bool {password.count >= 12 && password.utf8.count <= 4096 && !password.contains("\0")}
    private static func derive(_ password:String,_ salt:Data,_ rounds:Int)throws->SymmetricKey {
        guard salt.count == 32, rounds == 1_000_000, password.utf8.count <= 4096,!password.isEmpty else {throw HostError.invalid("Unsupported vault key derivation parameters.")}
        let p=Data(password.utf8);var output=Data(count:32)
        let result=p.withUnsafeBytes { p in salt.withUnsafeBytes { s in output.withUnsafeMutableBytes { o in
            portlane_pbkdf2(p.bindMemory(to:UInt8.self).baseAddress,p.count,s.bindMemory(to:UInt8.self).baseAddress,s.count,UInt32(rounds),o.bindMemory(to:UInt8.self).baseAddress,o.count)
        }}}
        guard result == 0 else {throw HostError.invalid("Vault key derivation failed.")}
        defer {output.resetBytes(in:0..<output.count)}
        return SymmetricKey(data:output)
    }
    public static func seal(_ data:Data,key:SymmetricKey,aad:Data)throws->Data {
        guard let result=try AES.GCM.seal(data,using:key,authenticating:aad).combined else {throw HostError.invalid("Vault encryption failed.")};return result
    }
    public static func open(_ data:Data,key:SymmetricKey,aad:Data)throws->Data {try AES.GCM.open(AES.GCM.SealedBox(combined:data),using:key,authenticating:aad)}
    public static func decode(_ data:Data)throws->VaultEnvelope {
        guard data.count <= maxBytes else {throw HostError.invalid("Vault exceeds its supported size.")}
        let v=try JSONDecoder().decode(VaultEnvelope.self,from:data)
        guard v.version==1,v.kdf=="PBKDF2-HMAC-SHA256",v.rounds==1_000_000,v.salt.count==32,v.wrappedKey.count==60,v.encryptedIndex.count>=28 else {throw HostError.invalid("Unsupported or damaged vault.")};return v
    }
    public static func encode(_ envelope:VaultEnvelope)throws->Data {let data=try JSONEncoder().encode(envelope);guard data.count<=maxBytes else {throw HostError.invalid("Vault exceeds its supported size.")};return data}
    public static func create(password:String,key:SymmetricKey=SymmetricKey(size:.bits256),records:[String:Data]=[:])throws->VaultEnvelope {
        guard validMaster(password) else {throw HostError.invalid("Use a master password of at least 12 characters (maximum 4096 UTF-8 bytes).")}
        let salt=try random(32);let derived=try derive(password,salt,1_000_000)
        return VaultEnvelope(salt:salt,wrappedKey:try seal(key.withUnsafeBytes{Data($0)},key:derived,aad:wrapAAD),encryptedIndex:try encryptIndex(records,key:key))
    }
    public static func unlock(_ envelope:VaultEnvelope,password:String)throws->SymmetricKey {
        let derived=try derive(password,envelope.salt,envelope.rounds)
        var raw=try open(envelope.wrappedKey,key:derived,aad:wrapAAD)
        defer {raw.resetBytes(in:0..<raw.count)}
        guard raw.count==32 else {throw HostError.invalid("Invalid vault key.")};return SymmetricKey(data:raw)
    }
    public static func encryptIndex(_ records:[String:Data],key:SymmetricKey)throws->Data {try seal(JSONEncoder().encode(records),key:key,aad:indexAAD)}
    public static func index(_ envelope:VaultEnvelope,key:SymmetricKey)throws->[String:Data] {
        let data=try open(envelope.encryptedIndex,key:key,aad:indexAAD)
        let records=try JSONDecoder().decode([String:Data].self,from:data)
        guard records.count<=20000,records.allSatisfy({$0.key.utf8.count<=4096 && (29...4124).contains($0.value.count)}) else {throw HostError.invalid("Invalid vault records.")};return records
    }
    public static func encryptPassword(_ password:String,account:String,key:SymmetricKey)throws->Data {
        guard !password.isEmpty,password.utf8.count<=4096,AuthenticationPrompt.validResponse(password) else {throw HostError.invalid("Invalid saved password.")}
        return try seal(Data(password.utf8),key:key,aad:Data(("Portlane password v1:"+account).utf8))
    }
    public static func decryptPassword(_ data:Data,account:String,key:SymmetricKey)throws->String {
        var raw=try open(data,key:key,aad:Data(("Portlane password v1:"+account).utf8));defer{raw.resetBytes(in:0..<raw.count)}
        guard let result=String(data:raw,encoding:.utf8),!result.isEmpty,AuthenticationPrompt.validResponse(result) else {throw HostError.invalid("Invalid vault credential.")};return result
    }
}
#endif
