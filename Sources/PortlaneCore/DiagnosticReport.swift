import Foundation

/// Creates the five report payload files in a private, caller-created directory.
public enum DiagnosticReport {
    public static func write(store: DiagnosticStore, to directory: URL, system: [String: String]) throws {
        let fm = FileManager.default
        func open(_ name: String) throws -> FileHandle {
            let url = directory.appendingPathComponent(name)
            guard fm.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600]) else { throw CocoaError(.fileWriteUnknown) }
            return try FileHandle(forWritingTo: url)
        }
        let log = try open("portlane.log"); defer { try? log.close() }
        let all = try open("session-events.json"); defer { try? all.close() }
        let errors = try open("recent-errors.json"); defer { try? errors.close() }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]; encoder.dateEncodingStrategy = .iso8601
        let timestamp = ISO8601DateFormatter()
        var count = 0, errorCount = 0
        try all.write(contentsOf: Data("[\n".utf8)); try errors.write(contentsOf: Data("[\n".utf8))
        try store.visitRetainedRecords { r in
            let data = try encoder.encode(r)
            if count > 0 { try all.write(contentsOf: Data(",\n".utf8)) }
            try all.write(contentsOf: data); count += 1
            if r.level == .error || r.level == .warning {
                if errorCount > 0 { try errors.write(contentsOf: Data(",\n".utf8)) }
                try errors.write(contentsOf: data); errorCount += 1
            }
            try log.write(contentsOf: Data((Self.line(r, timestamp: timestamp) + "\n").utf8))
        }
        try all.write(contentsOf: Data("\n]\n".utf8)); try errors.write(contentsOf: Data("\n]\n".utf8))
        try log.close(); try all.close(); try errors.close()
        try PrivateFile.write(encoder.encode(system), to: directory.appendingPathComponent("system-info.json"))
        try PrivateFile.write(Data("Portlane diagnostic report. \(count) retained structured events. No credentials, endpoints, terminal output, commands or file names are collected.\n".utf8), to: directory.appendingPathComponent("report-summary.txt"))
    }
    public static func line(_ r: DiagnosticRecord, timestamp: ISO8601DateFormatter = ISO8601DateFormatter()) -> String {
        "\(timestamp.string(from: r.date))  \(r.level.consoleTitle)  \(r.event.component.uppercased())  \(r.event.message) [\(r.event.rawValue)]" + (r.code.map { " (code \($0))" } ?? "") + (r.sessionID.map { " [session \($0.uuidString)]" } ?? "")
    }
}
