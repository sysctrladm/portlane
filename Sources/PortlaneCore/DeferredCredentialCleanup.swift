import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Explicit deletion requests contain account identifiers only, never passwords.
/// A request is cancelled if that exact credential has become live again.
public enum DeferredCredentialCleanup {
    public static let name = "credential-removals.json"
    private static let maxBytes = 32 * 1024 * 1024
    private static func valid(_ account:String)->Bool {
        guard account.utf8.count<=4096, let split=account.firstIndex(of:"|"),
              UUID(uuidString:String(account[..<split])) != nil else{return false}
        return !account[account.index(after:split)...].isEmpty && !account.unicodeScalars.contains(where:CharacterSet.controlCharacters.contains)
    }
    public static func read(_ url:URL)throws->Set<String> {
        let fd=open(url.path,O_RDONLY|O_NOFOLLOW|O_CLOEXEC|O_NONBLOCK)
        if fd<0 && errno==ENOENT {return []}
        guard fd>=0 else{throw HostError.invalid("Cannot read deferred credential cleanup.")}
        let handle=FileHandle(fileDescriptor:fd,closeOnDealloc:true);defer{try? handle.close()}
        var st=stat();guard fstat(fd,&st)==0,(st.st_mode&S_IFMT)==S_IFREG,st.st_uid==getuid(),st.st_size<=maxBytes else{throw HostError.invalid("Unsafe credential cleanup file.")}
        let data=try handle.read(upToCount:maxBytes+1) ?? Data()
        guard data.count<=maxBytes else{throw HostError.invalid("Credential cleanup exceeds supported size.")}
        let entries=try JSONDecoder().decode(Set<String>.self,from:data)
        guard entries.count<=20000,entries.allSatisfy(valid) else{throw HostError.invalid("Invalid credential cleanup entries.")};return entries
    }
    public static func write(_ entries:Set<String>,to url:URL)throws {
        guard entries.count<=20000,entries.allSatisfy(valid) else{throw HostError.invalid("Invalid credential cleanup entries.")}
        let data=try JSONEncoder().encode(entries.sorted());guard data.count<=maxBytes else{throw HostError.invalid("Credential cleanup exceeds supported size.")}
        try PrivateFile.write(data,to:url)
    }
    public static func retain(account:String,live:[UUID:String],pending:Set<String>)->Bool {
        if let split=account.firstIndex(of:"|"),let id=UUID(uuidString:String(account[..<split])),live[id]==account {return true}
        return !pending.contains(account) && CredentialLifecycle.retain(account:account,live:live)
    }
}
