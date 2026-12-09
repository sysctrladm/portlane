import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Metrics are optional individually. A missing or malformed reading is never zero.
public struct RemoteStatistics: Equatable {
    public var cpu: Int?
    public var memory: Int?
    public var disk: Int?
    public init(cpu: Int? = nil, memory: Int? = nil, disk: Int? = nil) {
        self.cpu = cpu; self.memory = memory; self.disk = disk
    }
    public static let refreshInterval: TimeInterval = 5
    // Fixed read-only command; no host/user data or terminal input is interpolated.
    // CPU: two /proc/stat samples; memory: MemAvailable; disk: root filesystem.
    public static let command = #"""
    /bin/sh -c 'LC_ALL=C; export LC_ALL; printf "PLCPU1 "; head -n 1 /proc/stat 2>/dev/null || printf "\n"; sleep 1; printf "PLCPU2 "; head -n 1 /proc/stat 2>/dev/null || printf "\n"; awk "/^MemTotal:/ {print \"PLTOTAL\", \$2} /^MemAvailable:/ {print \"PLAVAIL\", \$2}" /proc/meminfo 2>/dev/null; df -P / 2>/dev/null | awk "NR==2 {print \"PLDISK\", \$5}"; exit 0'
    """#
    public static func parse(_ output: String) -> Self {
        guard output.utf8.count <= 4096 else { return .init() }
        var fields: [String: [Substring]] = [:]
        var duplicate = Set<String>()
        for line in output.split(whereSeparator: \.isNewline) {
            let parts = line.split(whereSeparator: \.isWhitespace)
            guard let label = parts.first, ["PLCPU1", "PLCPU2", "PLTOTAL", "PLAVAIL", "PLDISK"].contains(String(label)) else { continue }
            let key = String(label)
            if fields[key] != nil { duplicate.insert(key) }
            fields[key] = Array(parts.dropFirst())
        }
        for key in duplicate { fields[key] = nil }
        func counters(_ key: String) -> [UInt64]? {
            guard let row = fields[key], row.first == "cpu", row.count >= 5 else { return nil }
            let values = row.dropFirst().prefix(8).compactMap { UInt64($0) }
            guard values.count == min(8, row.count - 1) else { return nil }
            return values
        }
        func percentage(_ used: Double, _ total: Double) -> Int? {
            guard total > 0, used >= 0, used <= total else { return nil }
            return Int((100 * used / total).rounded())
        }
        var result = Self()
        if let a = counters("PLCPU1"), let b = counters("PLCPU2"), a.count == b.count,
           zip(a,b).allSatisfy({ $0.0 <= $0.1 }) {
            let delta = zip(a,b).map { Double($0.1 - $0.0) }
            let total = delta.reduce(0,+), idle = delta[3] + (delta.count > 4 ? delta[4] : 0)
            result.cpu = percentage(total-idle,total)
        }
        func single(_ key: String) -> UInt64? {
            guard let row = fields[key], row.count == 1 else { return nil }
            return UInt64(row[0])
        }
        if let total = single("PLTOTAL"), let available = single("PLAVAIL"), available <= total {
            result.memory = percentage(Double(total-available),Double(total))
        }
        if let row = fields["PLDISK"], row.count == 1, let value = row.first, value.last == "%", let n = Int(value.dropLast()), (0...100).contains(n) { result.disk = n }
        return result
    }
}

/// Unique, owner-only socket for one authenticated transport. It is not a shared
/// master across tabs, and a monitoring client cannot fall back to a new login.
public final class RemoteMonitorSocket: @unchecked Sendable {
    public let path: String
    private let directory: String
    public init?() {
        var template = Array("/tmp/portlane-stat.XXXXXXXX".utf8CString)
        guard let directory = template.withUnsafeMutableBufferPointer({ p -> String? in
            guard let base = p.baseAddress, let result = mkdtemp(base) else { return nil }
            return String(cString: result)
        }) else { return nil }
        self.directory = directory; self.path = directory + "/socket"
    }
    deinit { close() }
    public func close() { try? FileManager.default.removeItem(atPath: directory) }
    public func masterArguments(_ base: [String]) -> [String] {
        ["-o", "ControlMaster=yes", "-o", "ControlPath=" + path, "-o", "ControlPersist=no", "-o", "ForkAfterAuthentication=no"] + base
    }
    public var sampleArguments: [String] {
        ["-F", "/dev/null", "-S", path, "-T", "-n", "-o", "ControlMaster=no",
         "-o", "ControlPersist=no", "-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=yes",
         "-o", "ProxyCommand=/usr/bin/false", "-o", "ConnectTimeout=2", "-o", "ClearAllForwardings=yes",
         "-o", "ForwardAgent=no", "-o", "ForwardX11=no", "-o", "PermitLocalCommand=no",
         "-o", "IdentityAgent=none", "--", "portlane-monitor.invalid", RemoteStatistics.command]
    }
    public func sample() async -> RemoteStatistics {
        let token = RemoteSampleCancellation()
        return await withTaskCancellationHandler(operation: {
            await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .utility).async {
                    continuation.resume(returning: self.readSample(cancelled: { token.cancelled }))
                }
            }
        }, onCancel: { token.cancel() })
    }
    private func readSample(cancelled: () -> Bool) -> RemoteStatistics {
        guard !cancelled(), FileManager.default.fileExists(atPath: path) else { return .init() }
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
        process.arguments = sampleArguments
        process.environment = ["PATH":"/usr/bin:/bin", "LC_ALL":"C", "SSH_ASKPASS_REQUIRE":"never"]
        process.standardInput = FileHandle.nullDevice; process.standardOutput = pipe; process.standardError = FileHandle.nullDevice
        let reader = pipe.fileHandleForReading
        let fd = reader.fileDescriptor
        guard fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else { return .init() }
        do { try process.run() } catch { return .init() }
        try? pipe.fileHandleForWriting.close()
        defer {
            if process.isRunning { _ = kill(process.processIdentifier, SIGKILL) }
            process.waitUntilExit()
            try? reader.close()
        }
        let deadline = ProcessInfo.processInfo.systemUptime + 4
        var data = Data(), buffer = [UInt8](repeating: 0, count: 1024)
        while !cancelled(), ProcessInfo.processInfo.systemUptime < deadline {
            let n = buffer.withUnsafeMutableBytes { read(fd, $0.baseAddress, $0.count) }
            if n > 0 {
                data.append(contentsOf: buffer.prefix(n))
                if data.count > 4096 { return .init() }
            } else if n == 0 {
                if !process.isRunning {
                    return process.terminationStatus == 0 ? RemoteStatistics.parse(String(decoding: data, as: UTF8.self)) : .init()
                }
                Thread.sleep(forTimeInterval: 0.02)
            } else if errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR {
                Thread.sleep(forTimeInterval: 0.02)
            } else { return .init() }
        }
        return .init()
    }
}
private final class RemoteSampleCancellation: @unchecked Sendable {
    private let lock = NSLock(); private var value = false
    var cancelled: Bool { lock.lock(); defer { lock.unlock() }; return value }
    func cancel() { lock.lock(); value = true; lock.unlock() }
}
