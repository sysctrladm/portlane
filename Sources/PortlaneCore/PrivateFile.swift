import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Atomic replacement using a private sibling temporary file. The destination
/// is never opened for writing and its symlink, if any, is replaced, not followed.
public enum PrivateFile {
    public static func write(_ data:Data,to url:URL)throws {
        let temp=url.deletingLastPathComponent().appendingPathComponent(".portlane-"+UUID().uuidString)
        let fd=open(temp.path,O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC,0o600)
        guard fd>=0 else {throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno))}
        let handle=FileHandle(fileDescriptor:fd,closeOnDealloc:true)
        defer {try? handle.close();try? FileManager.default.removeItem(at:temp)}
        try handle.write(contentsOf:data)
        try handle.synchronize()
        try handle.close()
        guard rename(temp.path,url.path)==0 else {throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno))}
    }
}
