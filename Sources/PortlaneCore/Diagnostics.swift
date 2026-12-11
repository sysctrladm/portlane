import Foundation

public enum DiagnosticRetention {
    public static let choices = [1, 3, 7, 14, 30]
    public static let defaultDays = 7
    public static func days(_ value: Int) -> Int { choices.contains(value) ? value : defaultDays }
    public static func interval(_ value: Int) -> TimeInterval { TimeInterval(days(value)) * 86400 }
}

public enum LogLevel: Int, Codable, CaseIterable { case error, warning, info, debug, trace
    public var title: String { String(describing: self).capitalized }
    public var consoleTitle: String { self == .warning ? "WARN" : title.uppercased() }
}
/// Closed event vocabulary: arbitrary text, terminal bytes, paths, endpoints,
/// credentials and commands cannot enter a diagnostic event.
public enum DiagnosticEvent: String, Codable, CaseIterable {
    case loggingEnabled, loggingDisabled, applicationStarted, applicationStopped
    case workspaceLoaded, workspaceLoadFailed, workspaceSaved, workspaceSaveFailed
    case sshOpening, sshStarted, sshExited, sshStartFailed, localStarted, localExited, localStartFailed
    case serialStarted, serialConnected, serialExited, serialStartFailed, serialPortTestPassed, serialPortTestFailed, serialBreakRequested
    case sshTestStarted, sshTestPassed, sshTestFailed, sshTestCancelled
    case sftpStarted, sftpConnected, sftpExited, sftpFailed, sftpTransferStarted, sftpTransferCompleted, sftpTransferFailed, sftpTransferCancelled, sftpOperationFailed
    case credentialFound, credentialMissing, credentialReadFailed, credentialWriteFailed
    case sshConnectionTimeout, sshConnectionRefused, sshDNSFailed, sshHostKeyRejected, sshHostKeyChanged, sshAuthenticationRejected, sshNegotiationFailed
    case terminalResized, importPassed, importFailed, exportPassed, exportFailed
    case sshAuthenticated, sshReconnectRequested, sftpReconnectRequested, sftpOperationStarted, sftpOperationCompleted
    case vaultCreated, vaultUnlocked, vaultUnlockFailed, vaultCreateFailed, vaultLocked, vaultInactivityLock, vaultMacLock, vaultTouchIDPassed, vaultTouchIDFailed, vaultMutationFailed
    case monitorSampleFailed, monitorStale, monitorRecovered, monitorStarted, monitorStopped
    case uiRowClicked, uiContextRow, uiSelectionMismatch, uiSelectionChanged
    case workspaceTabOpened, workspaceTabClosed, workspacePaneClosed, workspaceSplit, workspaceRestore, workspaceScriptFailed
    case settingsReset, settingsRestored, settingsValidationFailed
    case performanceMainStall, performanceMainRecovered, performanceMemoryPressure
    case applicationUnexpectedExit, applicationCrashReported, applicationHangReported
    case diagnosticsWriteFailed, diagnosticsRecordsDropped, diagnosticsMalformedRecords, diagnosticsSelfTest
    /// Best-effort classification of OpenSSH stderr; never return or store the input.
    public static func sshError(_ text:String)->Self? {
        let s=text.lowercased()
        if s.contains("remote host identification has changed") {return .sshHostKeyChanged}
        if s.contains("host key verification failed") {return .sshHostKeyRejected}
        if s.contains("permission denied") && (s.contains("publickey") || s.contains("password") || s.contains("keyboard-interactive")) {return .sshAuthenticationRejected}
        if s.contains("could not resolve hostname") || s.contains("name or service not known") {return .sshDNSFailed}
        if s.contains("connection refused") {return .sshConnectionRefused}
        if s.contains("connection timed out") || s.contains("operation timed out") {return .sshConnectionTimeout}
        if s.contains("no matching") || s.contains("unable to negotiate") {return .sshNegotiationFailed}
        return nil
    }
    /// A human-readable rendering of the closed event vocabulary, never external text.
    public var message: String {
        switch self {
        case .loggingEnabled: return "Diagnostic Logging Enabled"
        case .loggingDisabled: return "Diagnostic Logging Disabled"
        case .performanceMainStall: return "Main Queue Response Delayed"
        case .performanceMainRecovered: return "Main Queue Response Recovered"
        case .credentialFound: return "Credential Retrieved Successfully"
        case .credentialMissing: return "Saved Credential Not Found"
        case .sshStarted: return "SSH Process Started"
        case .sshExited: return "SSH Process Exited"
        case .sshHostKeyRejected: return "SSH Host Key Rejected"
        case .sshHostKeyChanged: return "HOST_KEY_CHANGED"
        case .sshDNSFailed: return "SSH DNS Resolution Failed"
        case .sshAuthenticationRejected: return "SSH Authentication Rejected"
        case .sshConnectionTimeout: return "SSH Connection Timed Out"
        case .sshConnectionRefused: return "SSH Connection Refused"
        default:
            let words = rawValue.replacingOccurrences(of: "([a-z0-9])([A-Z])", with: "$1 $2", options: .regularExpression)
            return words.split(separator: " ").map { word in
                let lower = word.lowercased()
                return ["ssh", "sftp", "dns"].contains(lower) ? lower.uppercased() : word.capitalized
            }.joined(separator: " ")
        }
    }
    public var component: String {
        let s = rawValue
        if s.hasPrefix("ssh") { return "SSH" }; if s.hasPrefix("serial") { return "Serial" }
        if s.hasPrefix("sftp") { return "SFTP" }; if s.hasPrefix("credential") || s.hasPrefix("vault") { return "Vault" }
        if s.hasPrefix("monitor") { return "Monitoring" }; if s.hasPrefix("ui") { return "Interface" }
        if s.hasPrefix("settings") { return "Settings" }; if s.hasPrefix("performance") { return "Performance" }
        if s.hasPrefix("diagnostics") { return "Diagnostics" }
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
    /// Ephemeral random connection ID, never a saved host ID or endpoint.
    public let sessionID: UUID?
    public let timestampMS: Int64?
    public let operationID: UUID?
    public let durationMS: Int?
    public let attempt: Int?
    public let selectedRow: Int?
    public init(date: Date = Date(), level: LogLevel, event: DiagnosticEvent, code: Int? = nil, sessionID: UUID? = nil, operationID: UUID? = nil, durationMS: Int? = nil, attempt: Int? = nil, selectedRow: Int? = nil) {
        self.date = date; self.level = level; self.event = event; self.code = code; self.sessionID = sessionID
        self.timestampMS = Int64(exactly: (date.timeIntervalSince1970 * 1000).rounded(.down))
        self.operationID = operationID; self.durationMS = durationMS; self.attempt = attempt; self.selectedRow = selectedRow
    }
}
/// Thread-safe local log store. Each file is bounded, with age and total-size pruning.
public final class DiagnosticStore {
    private let lock = NSLock()
    private let directory: URL
    private let maxBytes: Int
    private var retention: TimeInterval
    private let chunkBytes: Int
    public init(directory: URL, maxBytes: Int = 50_000_000, retention: TimeInterval = 7*86400, chunkBytes: Int = 512_000) {
        self.directory = directory; self.maxBytes = max(256,maxBytes); self.retention = max(0,retention); self.chunkBytes = max(128,min(chunkBytes,maxBytes))
    }
    private var fm: FileManager { .default }
    private func files() throws -> [URL] {
        let entries: [URL]
        do {
            entries = try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            return []
        }
        return entries.filter {
            guard $0.lastPathComponent.hasPrefix("events-"), $0.pathExtension == "jsonl", let v = try? $0.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]) else { return false }
            return v.isRegularFile == true && v.isSymbolicLink != true
        }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
    private func size(_ u: URL) -> Int { (try? u.resourceValues(forKeys:[.fileSizeKey]).fileSize) ?? 0 }
    private func prune(_ now: Date) throws {
        var list = try files()
        for u in list { if let date = try? u.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate, now.timeIntervalSince(date) > retention { try fm.removeItem(at:u) } }
        list = try files(); var total = list.reduce(0) { $0 + size($1) }
        for u in list where total > maxBytes { total -= size(u); try fm.removeItem(at:u) }
    }
    public func append(_ record: DiagnosticRecord) throws {
        lock.lock(); defer { lock.unlock() }
        try fm.createDirectory(at:directory,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        try prune(Date())
        var line = try JSONEncoder().encode(record); line.append(10)
        let last = try files().last
        let day = Int(Date().timeIntervalSince1970/86400)
        let prefix = "events-\(day)-"
        let target: URL
        if let last, last.lastPathComponent.hasPrefix(prefix), last.lastPathComponent.contains("-main-"), size(last)+line.count <= chunkBytes { target = last }
        else { target = directory.appendingPathComponent(prefix + String(format:"%020.0f",Date().timeIntervalSince1970*1_000_000) + "-main-" + UUID().uuidString + ".jsonl") }
        if !fm.fileExists(atPath:target.path) { guard fm.createFile(atPath:target.path,contents:nil,attributes:[.posixPermissions:0o600]) else { throw CocoaError(.fileWriteUnknown) } }
        let handle = try FileHandle(forWritingTo:target); defer { try? handle.close() }; try handle.seekToEnd(); try handle.write(contentsOf:line)
        try prune(Date())
    }
    public func records(limit: Int = 2000) -> [DiagnosticRecord] {
        (try? previewRecords(limit: limit)) ?? []
    }
    public func previewRecords(limit: Int = 2000) throws -> [DiagnosticRecord] {
        lock.lock(); defer { lock.unlock() }; try prune(Date())
        guard limit > 0 else { return [] }
        var result: [DiagnosticRecord] = []; let decoder = JSONDecoder()
        for u in try files().reversed() {
            let data = try Data(contentsOf: u)
            for line in data.split(separator: 10).reversed() {
                if let r = try? decoder.decode(DiagnosticRecord.self, from: Data(line)) {
                    result.append(r)
                    if result.count >= limit { return Array(result.reversed()) }
                }
            }
        }
        return Array(result.reversed())
    }
    /// Update policy immediately, including when logging is disabled.
    public func setRetention(_ interval: TimeInterval, now: Date = Date()) throws {
        lock.lock(); defer { lock.unlock() }
        retention = max(0, interval)
        try prune(now)
    }
    public func storageBytes() throws -> Int {
        lock.lock(); defer { lock.unlock() }
        try prune(Date())
        return try files().reduce(0) { $0 + size($1) }
    }
    public func prepareDirectory() throws {
        lock.lock(); defer { lock.unlock() }
        try fm.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }
    /// Visit the complete retained snapshot in file order, without accumulating it in memory.
    /// The callback must not call back into this store.
    @discardableResult public func visitRetainedRecords(_ visit: (DiagnosticRecord) throws -> Void) throws -> Int {
        lock.lock(); defer { lock.unlock() }
        try prune(Date())
        let decoder = JSONDecoder()
        var malformed = 0
        for u in try files() {
            let data = try Data(contentsOf: u)
            for line in data.split(separator: 10) {
                if let record = try? decoder.decode(DiagnosticRecord.self, from: Data(line)) {
                    try visit(record)
                } else { malformed += 1 }
            }
        }
        return malformed
    }
    public func malformedCount() throws -> Int { try visitRetainedRecords { _ in } }
    public func clear() throws { lock.lock(); defer { lock.unlock() }; for u in try files() { try fm.removeItem(at:u) } }
}
