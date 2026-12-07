import Foundation

public enum LogLevel: Int, Codable, CaseIterable { case error, warning, info, debug, trace
    public var title: String { String(describing: self).capitalized }
}
/// Closed event vocabulary: arbitrary text, terminal bytes, paths, endpoints,
/// credentials and commands cannot enter a diagnostic event.
public enum DiagnosticEvent: String, Codable, CaseIterable {
    case loggingEnabled, loggingDisabled, applicationStarted, applicationStopped
    case workspaceLoaded, workspaceLoadFailed, workspaceSaved, workspaceSaveFailed
    case sshStarted, sshExited, sshStartFailed, localStarted, localExited, localStartFailed
    case serialStarted, serialConnected, serialExited, serialStartFailed, serialPortTestPassed, serialPortTestFailed, serialBreakRequested
    case sshTestStarted, sshTestPassed, sshTestFailed, sshTestCancelled
    case sftpStarted, sftpConnected, sftpExited, sftpFailed, sftpTransferStarted, sftpTransferCompleted, sftpTransferFailed, sftpTransferCancelled, sftpOperationFailed
    case credentialFound, credentialMissing, credentialReadFailed, credentialWriteFailed
    case sshConnectionTimeout, sshConnectionRefused, sshDNSFailed, sshHostKeyRejected, sshAuthenticationRejected, sshNegotiationFailed
    case terminalResized, importPassed, importFailed, exportPassed, exportFailed
    /// Best-effort classification of OpenSSH stderr; never return or store the input.
    public static func sshError(_ text:String)->Self? {
        let s=text.lowercased()
        if s.contains("remote host identification has changed") || s.contains("host key verification failed") {return .sshHostKeyRejected}
        if s.contains("permission denied") && (s.contains("publickey") || s.contains("password") || s.contains("keyboard-interactive")) {return .sshAuthenticationRejected}
        if s.contains("could not resolve hostname") || s.contains("name or service not known") {return .sshDNSFailed}
        if s.contains("connection refused") {return .sshConnectionRefused}
        if s.contains("connection timed out") || s.contains("operation timed out") {return .sshConnectionTimeout}
        if s.contains("no matching") || s.contains("unable to negotiate") {return .sshNegotiationFailed}
        return nil
    }
    public var component: String {
        let s = rawValue
        if s.hasPrefix("ssh") { return "SSH" }; if s.hasPrefix("serial") { return "Serial" }
        if s.hasPrefix("sftp") { return "SFTP" }; if s.hasPrefix("credential") { return "Keychain" }
        if s.hasPrefix("terminal") || s.hasPrefix("local") { return "Terminal" }
        if s.hasPrefix("workspace") || s.hasPrefix("import") || s.hasPrefix("export") { return "Workspace" }
        return "Application"
    }
}
public struct DiagnosticRecord: Codable, Equatable {
    public let date: Date
    public let level: LogLevel
    public let event: DiagnosticEvent
    public let code: Int?
    public init(date: Date = Date(), level: LogLevel, event: DiagnosticEvent, code: Int? = nil) {
        self.date = date; self.level = level; self.event = event; self.code = code
    }
}
/// Thread-safe local log store. Each file is bounded, with age and total-size pruning.
public final class DiagnosticStore {
    private let lock = NSLock()
    private let directory: URL
    private let maxBytes: Int
    private let retention: TimeInterval
    private let chunkBytes: Int
    public init(directory: URL, maxBytes: Int = 50_000_000, retention: TimeInterval = 7*86400, chunkBytes: Int = 512_000) {
        self.directory = directory; self.maxBytes = max(256,maxBytes); self.retention = max(0,retention); self.chunkBytes = max(128,min(chunkBytes,maxBytes))
    }
    private var fm: FileManager { .default }
    private func files() -> [URL] {
        ((try? fm.contentsOfDirectory(at:directory,includingPropertiesForKeys:[.contentModificationDateKey,.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])) ?? []).filter {
            guard $0.lastPathComponent.hasPrefix("events-"), $0.pathExtension == "jsonl", let v = try? $0.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey]) else { return false }
            return v.isRegularFile == true && v.isSymbolicLink != true
        }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
    private func size(_ u: URL) -> Int { (try? u.resourceValues(forKeys:[.fileSizeKey]).fileSize) ?? 0 }
    private func prune(_ now: Date) throws {
        var list = files()
        for u in list { if let date = try? u.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate, now.timeIntervalSince(date) > retention { try fm.removeItem(at:u) } }
        list = files(); var total = list.reduce(0) { $0 + size($1) }
        for u in list where total > maxBytes { total -= size(u); try fm.removeItem(at:u) }
    }
    public func append(_ record: DiagnosticRecord) throws {
        lock.lock(); defer { lock.unlock() }
        try fm.createDirectory(at:directory,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        try prune(Date())
        var line = try JSONEncoder().encode(record); line.append(10)
        let last = files().last
        let day = Int(Date().timeIntervalSince1970/86400)
        let prefix = "events-\(day)-"
        let target: URL
        if let last, last.lastPathComponent.hasPrefix(prefix), size(last)+line.count <= chunkBytes { target = last }
        else { target = directory.appendingPathComponent(prefix + String(format:"%020.0f",Date().timeIntervalSince1970*1_000_000) + "-" + UUID().uuidString + ".jsonl") }
        if !fm.fileExists(atPath:target.path) { guard fm.createFile(atPath:target.path,contents:nil,attributes:[.posixPermissions:0o600]) else { throw CocoaError(.fileWriteUnknown) } }
        let handle = try FileHandle(forWritingTo:target); defer { try? handle.close() }; try handle.seekToEnd(); try handle.write(contentsOf:line)
        try prune(Date())
    }
    public func records(limit: Int = 2000) -> [DiagnosticRecord] {
        lock.lock(); defer { lock.unlock() }; try? prune(Date())
        guard limit > 0 else { return [] }
        var result:[DiagnosticRecord] = []; let decoder = JSONDecoder()
        for u in files().reversed() { guard let data = try? Data(contentsOf:u) else { continue }; for line in data.split(separator:10).reversed() { if let r = try? decoder.decode(DiagnosticRecord.self,from:Data(line)) { result.append(r); if result.count >= limit { return Array(result.reversed()) } } } }
        return Array(result.reversed())
    }
    public func clear() throws { lock.lock(); defer { lock.unlock() }; for u in files() { try fm.removeItem(at:u) } }
}
