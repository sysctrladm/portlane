import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

public struct SFTPEntry: Identifiable, Equatable {
    public let name: String
    public let size: UInt64?
    public let mode: UInt32?
    public let modified: Date?
    public var id: String { name }
    public var directory: Bool { (mode ?? 0) & 0xF000 == 0x4000 }
    public var regular: Bool { (mode ?? 0) & 0xF000 == 0x8000 }
    public var symlink: Bool { (mode ?? 0) & 0xF000 == 0xA000 }
    public init(name:String,size:UInt64?,mode:UInt32?,modified:Date?) { self.name=name; self.size=size; self.mode=mode; self.modified=modified }
}
public enum SFTPError: LocalizedError {
    case protocolError(String), status(UInt32,String), cancelled, destinationExists
    public var errorDescription: String? { switch self { case .protocolError(let message):return message; case .status(let code,let message):return "SFTP \(code): \(message)"; case .cancelled:return "Transfer cancelled."; case .destinationExists:return "Destination already exists. Existing files are not overwritten." } }
}
public struct SFTPBuffer {
    public var data = Data(); private var offset = 0
    public init(_ data:Data = Data()) { self.data=data }
    public var remaining:Int {data.count-offset}
    public mutating func byte(_ value:UInt8) { data.append(value) }
    public mutating func u32(_ value:UInt32) { var n=value.bigEndian; withUnsafeBytes(of:&n){data.append(contentsOf:$0)} }
    public mutating func u64(_ value:UInt64) { u32(UInt32(value >> 32)); u32(UInt32(truncatingIfNeeded:value)) }
    public mutating func blob(_ value:Data) { u32(UInt32(value.count)); data.append(value) }
    public mutating func string(_ value:String) { blob(Data(value.utf8)) }
    public mutating func take(_ n:Int) throws -> Data { guard n >= 0, n <= data.count-offset else { throw SFTPError.protocolError("Truncated SFTP packet.") }; defer{offset += n}; return data.subdata(in:offset..<(offset+n)) }
    public mutating func readByte() throws -> UInt8 { try take(1).first! }
    public mutating func read32() throws -> UInt32 { try take(4).reduce(UInt32(0)){($0 << 8)|UInt32($1)} }
    public mutating func read64() throws -> UInt64 { let hi=try read32(); let lo=try read32(); return UInt64(hi)<<32|UInt64(lo) }
    public mutating func readBlob() throws -> Data { try take(Int(read32())) }
    public mutating func readString() throws -> String { guard let s=String(data:try readBlob(),encoding:.utf8) else { throw SFTPError.protocolError("Server returned a non-UTF-8 filename or message.") }; return s }
    public mutating func attrs(_ name:String) throws -> SFTPEntry {
        let flags=try read32(); guard flags & ~UInt32(0x8000000f) == 0 else { throw SFTPError.protocolError("Unsupported SFTP attribute flags.") }; var size:UInt64?; var mode:UInt32?; var date:Date?
        if flags & 1 != 0 { size=try read64() }
        if flags & 2 != 0 { _=try read32(); _=try read32() }
        if flags & 4 != 0 { mode=try read32() }
        if flags & 8 != 0 { _=try read32(); date=Date(timeIntervalSince1970:TimeInterval(try read32())) }
        if flags & 0x80000000 != 0 { let count=try read32(); guard count <= 1024 else {throw SFTPError.protocolError("Too many SFTP attributes.")}; for _ in 0..<count {_=try readBlob();_=try readBlob()} }
        return SFTPEntry(name:name,size:size,mode:mode,modified:date)
    }
}
// SFTP v3 over an already authenticated, binary-safe SSH subsystem. Single worker only.
public final class SFTPClient {
    private let input:FileHandle; private let output:FileHandle; private var sequence:UInt32=0
    public private(set) var supportsAtomicReplace=false
    private let timeout:TimeInterval
    private let lock=NSLock()
    private var invalid=false
    public init(input:FileHandle,output:FileHandle,timeout:TimeInterval=120) {
        self.input=input;self.output=output;self.timeout=max(0.05,min(timeout.isFinite ? timeout : 120,600))
        #if canImport(Darwin)
        _ = fcntl(output.fileDescriptor,F_SETNOSIGPIPE,1)
        #endif
    }
    public func invalidate() { lock.lock();invalid=true;lock.unlock() }
    private var unusable:Bool { lock.lock();defer{lock.unlock()};return invalid }
    private func deadline()->UInt64 { DispatchTime.now().uptimeNanoseconds + UInt64(timeout * 1_000_000_000) }
    private func wait(_ fd:Int32,_ events:Int16,_ end:UInt64)throws {
        while true {
            guard !unusable else {throw SFTPError.cancelled}
            let now=DispatchTime.now().uptimeNanoseconds
            guard now<end else {invalidate();throw SFTPError.protocolError("SFTP operation timed out; reconnect before retrying.")}
            var descriptor=pollfd(fd:fd,events:events,revents:0)
            let milliseconds=Int32(min(100,max(1,(end-now)/1_000_000)))
            let count=poll(&descriptor,1,milliseconds)
            if count<0 && errno==EINTR {continue}
            if count<0 || descriptor.revents & Int16(POLLERR | POLLNVAL) != 0 {invalidate();throw SFTPError.protocolError("SFTP transport failed.")}
            if count>0 && descriptor.revents & Int16(POLLHUP) != 0 && events==Int16(POLLOUT) {invalidate();throw SFTPError.protocolError("SFTP transport closed.")}
            if count>0 && descriptor.revents & (events | Int16(POLLHUP)) != 0 {return}
        }
    }
    private func read(_ count:Int,_ end:UInt64) throws -> Data {
        var result=Data();let fd=input.fileDescriptor
        while result.count<count {
            try wait(fd,Int16(POLLIN),end)
            var buffer=[UInt8](repeating:0,count:min(65536,count-result.count))
            let n=buffer.withUnsafeMutableBytes { bytes in
                #if canImport(Darwin)
                Darwin.read(fd,bytes.baseAddress,bytes.count)
                #else
                Glibc.read(fd,bytes.baseAddress,bytes.count)
                #endif
            }
            if n<0 && (errno==EINTR || errno==EAGAIN) {continue}
            guard n>0 else {invalidate();throw SFTPError.protocolError("SSH/SFTP connection closed.")}
            result.append(contentsOf:buffer.prefix(n))
        };return result
    }
    private func packet() throws -> SFTPBuffer { let end=deadline();var header=SFTPBuffer(try read(4,end));let size=Int(try header.read32());guard size>0 && size<=16*1024*1024 else {invalidate();throw SFTPError.protocolError("Invalid SFTP packet length.")};return SFTPBuffer(try read(size,end)) }
    private func send(_ body:SFTPBuffer) throws {
        var frame=SFTPBuffer();frame.blob(body.data);let fd=output.fileDescriptor;let end=deadline()
        let flags=fcntl(fd,F_GETFL)
        guard flags>=0,fcntl(fd,F_SETFL,flags | O_NONBLOCK)>=0 else {invalidate();throw SFTPError.protocolError("Cannot configure SFTP transport.")}
        defer{_ = fcntl(fd,F_SETFL,flags)}
        try frame.data.withUnsafeBytes { bytes in
            var offset=0
            while offset<bytes.count {
                try wait(fd,Int16(POLLOUT),end)
                #if canImport(Darwin)
                let n=Darwin.write(fd,bytes.baseAddress!.advanced(by:offset),bytes.count-offset)
                #else
                let n=Glibc.write(fd,bytes.baseAddress!.advanced(by:offset),bytes.count-offset)
                #endif
                if n<0 && (errno==EINTR || errno==EAGAIN) {continue}
                guard n>0 else {invalidate();throw SFTPError.protocolError("SFTP transport write failed.")}
                offset += n
            }
        }
    }
    public func initialize() throws {var b=SFTPBuffer();b.byte(1);b.u32(3);try send(b);var p=try packet();guard try p.readByte()==2,try p.read32()==3 else {throw SFTPError.protocolError("Server does not support SFTP v3.")};while p.remaining>0 {let name=try p.readString();let version=try p.readString();if name=="posix-rename@openssh.com",version=="1" {supportsAtomicReplace=true}}}
    private func request(_ kind:UInt8,_ encode:(inout SFTPBuffer)->Void) throws -> (UInt8,SFTPBuffer) {sequence &+= 1;var b=SFTPBuffer();b.byte(kind);b.u32(sequence);encode(&b);try send(b);var p=try packet();let type=try p.readByte();guard try p.read32()==sequence else {invalidate();throw SFTPError.protocolError("Mismatched SFTP response.")};return(type,p)}
    private func check(_ type:UInt8,_ buffer:inout SFTPBuffer,_ expected:UInt8) throws {if type==101 {let code=try buffer.read32();if code==0 {if expected==101{return};throw SFTPError.protocolError("Unexpected success status instead of response data.")};let message=(try? buffer.readString()) ?? "Server returned an error";throw SFTPError.status(code,message)};guard type==expected else {throw SFTPError.protocolError("Unexpected SFTP response \(type).")}}
    private func status(_ kind:UInt8,_ encode:(inout SFTPBuffer)->Void) throws {var (type,b)=try request(kind,encode);try check(type,&b,101)}
    private func handle(_ kind:UInt8,_ encode:(inout SFTPBuffer)->Void) throws -> Data {var (type,b)=try request(kind,encode);try check(type,&b,102);return try b.readBlob()}
    private func close(_ h:Data) throws {try status(4){$0.blob(h)}}
    public static func child(_ base:String,_ name:String) throws -> String {guard !name.isEmpty,name != ".",name != "..",!name.contains("/"),!name.contains("\0") else {throw SFTPError.protocolError("Unsafe file name.")};return base.hasSuffix("/") ? base+name : base+"/"+name}
    public func realpath(_ path:String) throws -> String {var (type,b)=try request(16){$0.string(path)};try check(type,&b,104);guard try b.read32()>0 else {throw SFTPError.protocolError("Empty realpath response.")};return try b.readString()}
    public func stat(_ path:String) throws -> SFTPEntry {var (type,b)=try request(7){$0.string(path)};try check(type,&b,105);return try b.attrs((path as NSString).lastPathComponent)}
    public func list(_ path:String) throws -> [SFTPEntry] {
        let h=try handle(11){$0.string(path)};defer{try? close(h)};var result:[SFTPEntry]=[];var names=Set<String>();var nameBytes=0;var totalEntries=0
        while true {var (type,b)=try request(12){$0.blob(h)};if type==101 {let code=try b.read32();if code==1 {break};throw SFTPError.status(code,(try? b.readString()) ?? "Directory read failed")};try check(type,&b,104);let n=try b.read32();guard n>0,n<=100000,totalEntries+Int(n)<=200000 else {throw SFTPError.protocolError("Directory listing exceeds supported limits.")};totalEntries += Int(n);for _ in 0..<n {let name=try b.readString();_=try b.readBlob();let entry=try b.attrs(name);if name != "." && name != ".." { _=try Self.child(path,name);nameBytes += name.utf8.count;guard name.utf8.count<=4096,nameBytes<=32*1024*1024,names.insert(name).inserted else {throw SFTPError.protocolError("Invalid or excessive directory names.")};result.append(entry)}}};return result
    }
    public func mkdir(_ path:String) throws {try status(14){$0.string(path);$0.u32(0)}}
    public func remove(_ path:String,directory:Bool) throws {try status(directory ? 15 : 13){$0.string(path)}}
    public func rename(_ source:String,to destination:String) throws {try status(18){$0.string(source);$0.string(destination)}}
    public func upload(_ local:URL,to remote:String,cancel:()->Bool,progress:(UInt64)->Void) throws {
        try upload(TransferDirectory(root:local.deletingLastPathComponent()),name:local.lastPathComponent,to:remote,cancel:cancel,progress:progress)
    }
    public func upload(_ directory:TransferDirectory,name:String,to remote:String,replacing expected:SFTPEntry?=nil,cancel:()->Bool,progress:(UInt64)->Void) throws {
        let file=try directory.openFile(name);defer{try? file.close()}
        var local=statSnapshot(file.fileDescriptor)
        guard let initial=local else {throw SFTPError.protocolError("Cannot verify local upload source.")}
        if cancel(){throw SFTPError.cancelled}
        // Never publish an incomplete file under its final name. A random
        // same-directory staging name is opened exclusively; standard v3
        // rename must reject an existing destination (not posix-rename).
        let parent=(remote as NSString).deletingLastPathComponent
        let destination=(remote as NSString).lastPathComponent
        try TransferDirectory.validate(destination)
        let root=parent.isEmpty ? "." : parent
        guard try stat(root).directory else {throw SFTPError.protocolError("Remote destination folder changed or is a symbolic link.")}
        if let expected {
            guard supportsAtomicReplace,expected.regular,try stat(remote)==expected else {throw SFTPError.destinationExists}
        } else {
            do { _ = try stat(remote);throw SFTPError.destinationExists }
            catch SFTPError.status(let code,_) where code==2 { /* absent */ }
        }
        if cancel(){throw SFTPError.cancelled}
        let temporary=try Self.child(root,".portlane-\(UUID().uuidString).part")
        let h=try handle(3){$0.string(temporary);$0.u32(0x2|0x8|0x20);$0.u32(4);$0.u32(0o600)}
        var closed=false
        defer{if !closed {try? close(h)}}
        do {
            var offset:UInt64=0
            while true {
                if cancel(){throw SFTPError.cancelled}
                guard let chunk=try file.read(upToCount:32768),!chunk.isEmpty else{break}
                guard offset<=initial.size,UInt64(chunk.count)<=initial.size-offset else{throw SFTPError.protocolError("Local source grew during upload.")}
                try status(6){$0.blob(h);$0.u64(offset);$0.blob(chunk)};offset += UInt64(chunk.count);progress(offset)
            }
            local=statSnapshot(file.fileDescriptor)
            guard local==initial,offset==initial.size else{throw SFTPError.protocolError("Local source changed during upload.")}
            var (type,attributes)=try request(8){$0.blob(h)};try check(type,&attributes,105)
            let written=try attributes.attrs(destination)
            guard written.regular,written.size==offset,let mode=written.mode,mode & 0o077 == 0 else{throw SFTPError.protocolError("Remote upload size or type could not be verified.")}
            try close(h);closed=true
            if cancel(){throw SFTPError.cancelled}
            let staged=try stat(temporary)
            guard staged.regular,staged.size==written.size,staged.modified==written.modified,staged.mode==written.mode else{throw SFTPError.protocolError("Remote staging file changed before publication.")}
            guard try stat(root).directory else {throw SFTPError.protocolError("Remote destination folder changed before publication.")}
            if cancel(){throw SFTPError.cancelled}
            if let expected {
                guard try stat(remote)==expected else {throw SFTPError.destinationExists}
                try status(200){$0.string("posix-rename@openssh.com");$0.string(temporary);$0.string(remote)}
            } else {try rename(temporary,to:remote)}
        } catch SFTPError.cancelled {
            // Finish the outstanding handle transaction before reusing this
            // connection. Do not mask a transport/close failure as cancellation.
            if !closed {
                closed=true
                do {try close(h)} catch {throw SFTPError.protocolError("Could not close the cancelled upload: \(error.localizedDescription)")}
            }
            // The random remote staging file may remain. Never unlink by name
            // after cancellation (SFTP v3 cannot unlink by handle).
            throw SFTPError.cancelled
        } catch {
            // Never unlink a remote pathname after failure; v3 has no unlink
            // by handle. Even rename has a residual source-name race.
            throw SFTPError.protocolError("Upload not confirmed: \(error.localizedDescription) Check for the partial file \(temporary) (enable Hidden Files) before retrying.")
        }
    }
    private struct LocalSnapshot:Equatable {let size:UInt64;let seconds:Int64;let nanos:Int64;let changedSeconds:Int64;let changedNanos:Int64}
    private func statSnapshot(_ fd:Int32)->LocalSnapshot? {
        #if canImport(Darwin)
        var info=Darwin.stat()
        #else
        var info=Glibc.stat()
        #endif
        guard fstat(fd,&info)==0,(info.st_mode&S_IFMT)==S_IFREG,info.st_size>=0 else{return nil}
        #if canImport(Darwin)
        return LocalSnapshot(size:UInt64(info.st_size),seconds:Int64(info.st_mtimespec.tv_sec),nanos:Int64(info.st_mtimespec.tv_nsec),changedSeconds:Int64(info.st_ctimespec.tv_sec),changedNanos:Int64(info.st_ctimespec.tv_nsec))
        #else
        return LocalSnapshot(size:UInt64(info.st_size),seconds:Int64(info.st_mtim.tv_sec),nanos:Int64(info.st_mtim.tv_nsec),changedSeconds:Int64(info.st_ctim.tv_sec),changedNanos:Int64(info.st_ctim.tv_nsec))
        #endif
    }
    public func download(_ remote:String,to local:URL,maxBytes:UInt64=100*1024*1024*1024,expectedSize:UInt64?=nil,cancel:()->Bool,progress:(UInt64)->Void) throws {
        try download(remote,to:TransferDirectory(root:local.deletingLastPathComponent()),name:local.lastPathComponent,maxBytes:maxBytes,expectedSize:expectedSize,cancel:cancel,progress:progress)
    }
    public func download(_ remote:String,to directory:TransferDirectory,name:String,replacing replacement:SFTPEntry?=nil,maxBytes:UInt64=100*1024*1024*1024,expectedSize:UInt64?=nil,cancel:()->Bool,progress:(UInt64)->Void) throws {
        try TransferDirectory.validate(name)
        if cancel(){throw SFTPError.cancelled}
        if let expectedSize,expectedSize>maxBytes {throw SFTPError.protocolError("Download exceeds configured batch limit.")}
        let before=try stat(remote)
        guard before.regular,!before.symlink else {throw SFTPError.protocolError("Remote source is not a regular file.")}
        if let expected=before.size ?? expectedSize,expected>maxBytes {throw SFTPError.protocolError("Download exceeds configured batch limit.")}
        let h=try handle(3){$0.string(remote);$0.u32(1);$0.u32(0)}
        var closed=false
        defer{if !closed {try? close(h)}}
        func closeTransfer()throws {
            closed=true
            do {try close(h)} catch {throw SFTPError.protocolError("Could not close the download: \(error.localizedDescription)")}
        }
        do {
            var (kind,attributes)=try request(8){$0.blob(h)}
            try check(kind,&attributes,105)
            let opened=try attributes.attrs(name)
            guard opened.regular,opened.size==before.size,opened.modified==before.modified else {throw SFTPError.protocolError("Remote source changed while opening.")}
            let temp=".portlane-\(UUID().uuidString).part"
            let file=try directory.createTemporary(temp)
            defer{try? file.close();directory.removeTemporary(temp)}
            var offset:UInt64=0
            while true {if cancel(){throw SFTPError.cancelled};var (type,b)=try request(5){$0.blob(h);$0.u64(offset);$0.u32(32768)};if type==101 {let code=try b.read32();if code==1 {break};throw SFTPError.status(code,(try? b.readString()) ?? "Read failed")};try check(type,&b,103);let chunk=try b.readBlob();guard !chunk.isEmpty,chunk.count<=32768 else {throw SFTPError.protocolError("Invalid SFTP data length.")};guard offset<=maxBytes,UInt64(chunk.count)<=maxBytes-offset else {throw SFTPError.protocolError("Download exceeds configured batch limit.")};try file.write(contentsOf:chunk);offset += UInt64(chunk.count);progress(offset)}
            guard opened.size.map({$0==offset}) ?? true else {throw SFTPError.protocolError("Remote file size changed during download.")}
            if cancel(){throw SFTPError.cancelled}
            var (finalKind,finalAttributes)=try request(8){$0.blob(h)}
            try check(finalKind,&finalAttributes,105)
            let final=try finalAttributes.attrs(name)
            guard final.regular,final.size==opened.size,final.modified==opened.modified else {throw SFTPError.protocolError("Remote source changed during download.")}
            try closeTransfer()
            if cancel(){throw SFTPError.cancelled}
            try file.close();try directory.publish(temp,to:name,replacing:replacement)
        } catch SFTPError.cancelled {
            if !closed {try closeTransfer()}
            throw SFTPError.cancelled
        }
    }
}
