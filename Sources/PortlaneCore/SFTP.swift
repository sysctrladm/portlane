import Foundation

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
    case protocolError(String), status(UInt32,String), cancelled
    public var errorDescription: String? { switch self { case .protocolError(let message):return message; case .status(let code,let message):return "SFTP \(code): \(message)"; case .cancelled:return "Transfer cancelled." } }
}
public struct SFTPBuffer {
    public var data = Data(); private var offset = 0
    public init(_ data:Data = Data()) { self.data=data }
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
        let flags=try read32(); var size:UInt64?; var mode:UInt32?; var date:Date?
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
    public init(input:FileHandle,output:FileHandle) {self.input=input;self.output=output}
    private func read(_ count:Int) throws -> Data { var result=Data(); while result.count<count { guard let chunk=try input.read(upToCount:count-result.count), !chunk.isEmpty else {throw SFTPError.protocolError("SSH/SFTP connection closed.")}; result.append(chunk) }; return result }
    private func packet() throws -> SFTPBuffer { var header=SFTPBuffer(try read(4)); let size=Int(try header.read32()); guard size>0 && size<=16*1024*1024 else {throw SFTPError.protocolError("Invalid SFTP packet length.")}; return SFTPBuffer(try read(size)) }
    private func send(_ body:SFTPBuffer) throws {var frame=SFTPBuffer();frame.blob(body.data);try output.write(contentsOf:frame.data)}
    public func initialize() throws {var b=SFTPBuffer();b.byte(1);b.u32(3);try send(b);var p=try packet();guard try p.readByte()==2,try p.read32()==3 else {throw SFTPError.protocolError("Server does not support SFTP v3.")}}
    private func request(_ kind:UInt8,_ encode:(inout SFTPBuffer)->Void) throws -> (UInt8,SFTPBuffer) {sequence &+= 1;var b=SFTPBuffer();b.byte(kind);b.u32(sequence);encode(&b);try send(b);var p=try packet();let type=try p.readByte();guard try p.read32()==sequence else {throw SFTPError.protocolError("Mismatched SFTP response.")};return(type,p)}
    private func check(_ type:UInt8,_ buffer:inout SFTPBuffer,_ expected:UInt8) throws {if type==101 {let code=try buffer.read32();if code==0 && expected==101 {return};let message=(try? buffer.readString()) ?? "Server returned an error";throw SFTPError.status(code,message)};guard type==expected else {throw SFTPError.protocolError("Unexpected SFTP response \(type).")}}
    private func status(_ kind:UInt8,_ encode:(inout SFTPBuffer)->Void) throws {var (type,b)=try request(kind,encode);try check(type,&b,101)}
    private func handle(_ kind:UInt8,_ encode:(inout SFTPBuffer)->Void) throws -> Data {var (type,b)=try request(kind,encode);try check(type,&b,102);return try b.readBlob()}
    private func close(_ h:Data) throws {try status(4){$0.blob(h)}}
    public static func child(_ base:String,_ name:String) throws -> String {guard !name.isEmpty,name != ".",name != "..",!name.contains("/"),!name.contains("\0") else {throw SFTPError.protocolError("Unsafe file name.")};return base.hasSuffix("/") ? base+name : base+"/"+name}
    public func realpath(_ path:String) throws -> String {var (type,b)=try request(16){$0.string(path)};try check(type,&b,104);guard try b.read32()>0 else {throw SFTPError.protocolError("Empty realpath response.")};return try b.readString()}
    public func stat(_ path:String) throws -> SFTPEntry {var (type,b)=try request(7){$0.string(path)};try check(type,&b,105);return try b.attrs((path as NSString).lastPathComponent)}
    public func list(_ path:String) throws -> [SFTPEntry] {
        let h=try handle(11){$0.string(path)};defer{try? close(h)};var result:[SFTPEntry]=[]
        while true {var (type,b)=try request(12){$0.blob(h)};if type==101 {let code=try b.read32();if code==1 {break};throw SFTPError.status(code,(try? b.readString()) ?? "Directory read failed")};try check(type,&b,104);let n=try b.read32();guard n>0,n<=100000,result.count+Int(n)<=200000 else {throw SFTPError.protocolError("Directory listing exceeds supported limits.")};for _ in 0..<n {let name=try b.readString();_=try b.readBlob();let entry=try b.attrs(name);if name != "." && name != ".." { _=try Self.child(path,name);result.append(entry)}}};return result
    }
    public func mkdir(_ path:String) throws {try status(14){$0.string(path);$0.u32(0)}}
    public func remove(_ path:String,directory:Bool) throws {try status(directory ? 15 : 13){$0.string(path)}}
    public func rename(_ source:String,to destination:String) throws {try status(18){$0.string(source);$0.string(destination)}}
    public func upload(_ local:URL,to remote:String,cancel:()->Bool,progress:(UInt64)->Void) throws {
        let file=try FileHandle(forReadingFrom:local);defer{try? file.close()}
        // WRITE | CREAT | EXCL: never silently replace a remote file.
        let h=try handle(3){$0.string(remote);$0.u32(0x2|0x8|0x20);$0.u32(0)};var complete=false
        defer{if !complete {try? close(h);try? remove(remote,directory:false)}}
        var offset:UInt64=0
        while let chunk=try file.read(upToCount:32768),!chunk.isEmpty {if cancel(){throw SFTPError.cancelled};try status(6){$0.blob(h);$0.u64(offset);$0.blob(chunk)};offset += UInt64(chunk.count);progress(offset)}
        try close(h);complete=true
    }
    public func download(_ remote:String,to local:URL,cancel:()->Bool,progress:(UInt64)->Void) throws {
        let h=try handle(3){$0.string(remote);$0.u32(1);$0.u32(0)};defer{try? close(h)}
        // Exclusive creation protects existing local files, including symlinks.
        let temp=local.deletingLastPathComponent().appendingPathComponent(".portlane-\(UUID().uuidString).part")
        guard FileManager.default.createFile(atPath:temp.path,contents:nil,attributes:[.posixPermissions:0o600]) else {throw SFTPError.protocolError("Cannot create local temporary file.")}
        defer{try? FileManager.default.removeItem(at:temp)}
        let file=try FileHandle(forWritingTo:temp);defer{try? file.close()};var offset:UInt64=0
        while true {if cancel(){throw SFTPError.cancelled};var (type,b)=try request(5){$0.blob(h);$0.u64(offset);$0.u32(32768)};if type==101 {let code=try b.read32();if code==1 {break};throw SFTPError.status(code,(try? b.readString()) ?? "Read failed")};try check(type,&b,103);let chunk=try b.readBlob();guard !chunk.isEmpty,chunk.count<=32768 else {throw SFTPError.protocolError("Invalid SFTP data length.")};try file.write(contentsOf:chunk);offset += UInt64(chunk.count);progress(offset)}
        try file.close();try FileManager.default.linkItem(at:temp,to:local)
    }
}
