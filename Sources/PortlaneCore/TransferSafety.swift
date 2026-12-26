import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// A pinned directory descriptor. Descendants are opened relative to this
/// descriptor, never through mutable intermediate pathname components.
public final class TransferDirectory {
    public let descriptor: Int32
    public init(root: URL) throws {
        // The explicitly chosen root may itself be a user-selected symlink.
        let fd = open(root.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard fd >= 0 else {throw SFTPError.protocolError("Cannot open local transfer directory.")}
        descriptor = fd
    }
    private init(descriptor: Int32) {self.descriptor=descriptor}
    deinit {close(descriptor)}
    public static func validate(_ name:String)throws { _ = try SFTPClient.child("/",name) }
    public func child(_ name:String,create:Bool=false)throws->TransferDirectory {
        try Self.validate(name)
        if create && mkdirat(descriptor,name,0o700) != 0 {
            if errno == EEXIST { throw SFTPError.destinationExists }
            throw SFTPError.protocolError("Cannot exclusively create destination folder.")
        }
        let fd=openat(descriptor,name,O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd>=0 else {throw SFTPError.protocolError("Local folder changed or is a symbolic link.")}
        return TransferDirectory(descriptor:fd)
    }
    public func entries()throws->[SFTPEntry] {
        let fd=openat(descriptor,".",O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard fd>=0 else {throw SFTPError.protocolError("Cannot read local folder.")}
        guard let directory=fdopendir(fd) else {close(fd);throw SFTPError.protocolError("Cannot list local folder.")}
        defer{closedir(directory)}
        var result:[SFTPEntry]=[]
        while true {
            errno=0
            guard let entry=readdir(directory) else {if errno != 0 {throw SFTPError.protocolError("Local directory read failed.")};break}
            let name:String?=withUnsafePointer(to:&entry.pointee.d_name) { ptr in
                ptr.withMemoryRebound(to:CChar.self,capacity:MemoryLayout.size(ofValue:entry.pointee.d_name)) {String(validatingUTF8:$0)}
            }
            guard let name else {throw SFTPError.protocolError("Non-UTF-8 local filename.")}
            if name=="." || name==".." {continue}
            try Self.validate(name)
            var info=stat()
            guard fstatat(descriptor,name,&info,AT_SYMLINK_NOFOLLOW)==0 else {throw SFTPError.protocolError("Local entry changed during listing.")}
            result.append(SFTPEntry(name:name,size:UInt64(max(0,info.st_size)),mode:UInt32(info.st_mode),modified:nil))
            guard result.count<=200000 else {throw SFTPError.protocolError("Local directory listing exceeds supported limits.")}
        }
        return result
    }
    public func openFile(_ name:String)throws->FileHandle {
        try Self.validate(name)
        let fd=openat(descriptor,name,O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd>=0 else {throw SFTPError.protocolError("Cannot open local file safely.")}
        var info=stat()
        guard fstat(fd,&info)==0,(info.st_mode&S_IFMT)==S_IFREG else {close(fd);throw SFTPError.protocolError("Local source is not a regular file.")}
        return FileHandle(fileDescriptor:fd,closeOnDealloc:true)
    }
    public func createTemporary(_ name:String)throws->FileHandle {
        try Self.validate(name)
        let fd=openat(descriptor,name,O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC,0o600)
        guard fd>=0 else {throw SFTPError.protocolError("Cannot create local temporary file safely.")}
        return FileHandle(fileDescriptor:fd,closeOnDealloc:true)
    }
    public func entry(_ name:String)throws->SFTPEntry? {
        try Self.validate(name)
        var info=stat()
        if fstatat(descriptor,name,&info,AT_SYMLINK_NOFOLLOW) != 0 {
            if errno == ENOENT {return nil}
            throw SFTPError.protocolError("Cannot inspect local destination.")
        }
        #if canImport(Darwin)
        let modified=Date(timeIntervalSince1970:Double(info.st_mtimespec.tv_sec)+Double(info.st_mtimespec.tv_nsec)/1e9)
        #else
        let modified=Date(timeIntervalSince1970:Double(info.st_mtim.tv_sec)+Double(info.st_mtim.tv_nsec)/1e9)
        #endif
        return SFTPEntry(name:name,size:UInt64(max(0,info.st_size)),mode:UInt32(info.st_mode),modified:modified)
    }
    public func publish(_ temporary:String,to name:String,replacing expected:SFTPEntry?=nil)throws {
        try Self.validate(temporary);try Self.validate(name)
        if let expected {
            guard expected.regular,try entry(name)==expected else {throw SFTPError.destinationExists}
            guard renameat(descriptor,temporary,descriptor,name)==0 else {throw SFTPError.protocolError("Cannot replace local destination.")}
            return
        }
        guard linkat(descriptor,temporary,descriptor,name,0)==0 else {
            if errno == EEXIST { throw SFTPError.destinationExists }
            throw SFTPError.protocolError("Cannot publish download without replacing an existing file.")
        }
    }
    public func removeTemporary(_ name:String) {if (try? Self.validate(name)) != nil {_ = unlinkat(descriptor,name,0)}}
}

/// Monotonic, throttled top-level progress. Nested files do not pretend to be
/// the whole directory. The final completion notification is separate.
public struct TransferProgress {
    private var lastTime:Double = -.infinity
    private var lastFraction:Double = 0
    public init() {}
    public mutating func update(completed:Int,total:Int,fileFraction:Double,now:Double,force:Bool=false)->Double? {
        guard total>0,now.isFinite,fileFraction.isFinite else{return nil}
        guard force || now-lastTime>=0.1 else{return nil}
        let fraction=max(lastFraction,min(1,max(0,(Double(completed)+min(1,max(0,fileFraction)))/Double(total))))
        lastTime=now;lastFraction=fraction;return fraction
    }
}
