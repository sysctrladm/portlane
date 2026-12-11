import Foundation

public enum DiagnosticPreferences {
    public static let performanceKey = "diagnosticPerformance"
    public static let terminationKey = "diagnosticTermination"
    public static func enabled(_ defaults: UserDefaults = .standard) -> Bool { defaults.object(forKey: "diagnosticEnabled") as? Bool ?? true }
    public static func level(_ defaults: UserDefaults = .standard) -> LogLevel { LogLevel(rawValue: defaults.object(forKey: "diagnosticLevel") as? Int ?? LogLevel.info.rawValue) ?? .info }
    public static func performance(_ defaults: UserDefaults = .standard) -> Bool { defaults.object(forKey: performanceKey) as? Bool ?? true }
    public static func termination(_ defaults: UserDefaults = .standard) -> Bool { defaults.object(forKey: terminationKey) as? Bool ?? true }
}
public struct DiagnosticTiming: Codable, Equatable {
    public private(set) var count = 0
    public private(set) var totalMS: Int64 = 0
    public private(set) var maximumMS = 0
    public init() {}
    public mutating func add(_ ms: Int) { guard ms >= 0, ms <= Int32.max else { return }; count += 1; totalMS += Int64(ms); maximumMS = max(maximumMS, ms) }
}
/// Emit only transitions, not every failed polling tick. A partial sample is valid on non-Linux hosts.
public struct DiagnosticSampleHealth {
    public private(set) var failures = 0
    public init() {}
    public mutating func observe(available: Bool) -> DiagnosticEvent? {
        if available { let previous = failures; failures = 0; return previous > 0 ? .monitorRecovered : nil }
        failures = min(failures + 1, 4)
        return failures == 1 ? .monitorSampleFailed : failures == 3 ? .monitorStale : nil
    }
}
/// A marker means an unclean exit, not necessarily a crash (power loss or force quit are possible).
/// Call only after acquiring the app's workspace lock.
public struct DiagnosticLifecycleMarker {
    private let url: URL
    public init(directory: URL) { url = directory.appendingPathComponent("run-active.marker") }
    public func begin() throws -> Bool {
        let previous = FileManager.default.fileExists(atPath: url.path)
        try PrivateFile.write(Data("active".utf8), to: url)
        return previous
    }
    public func end() throws { if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) } }
}

/// Return numeric protocol codes only; never retain server-supplied error text.
public enum DiagnosticErrorCode {
    public static func sftp(_ error: Error) -> Int? {
        guard let sftp=error as? SFTPError else {return nil}
        if case .status(let code,_) = sftp {return Int(code)}
        return nil
    }
}
