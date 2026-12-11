import Foundation

/// Creates the report payload files in a private, caller-created directory.
public enum DiagnosticReport {
    public static func write(store: DiagnosticStore, to directory: URL, system: [String: String], health: [String: String] = [:], configuration: [String: String] = [:]) throws {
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
        let timestamp = ISO8601DateFormatter(); timestamp.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var count = 0, errorCount = 0, warnings = 0, errorsOnly = 0
        var performance: [String: DiagnosticTiming] = [:], crashes: [String: Int] = [:], issues: [String: Int] = [:]
        try all.write(contentsOf: Data("[\n".utf8)); try errors.write(contentsOf: Data("[\n".utf8))
        let malformed = try store.visitRetainedRecords { r in
            if r.level == .warning { warnings += 1 }; if r.level == .error { errorsOnly += 1 }
            if r.level == .warning || r.level == .error { issues[r.event.rawValue, default: 0] += 1 }
            if let ms = r.durationMS { performance[r.event.rawValue, default: DiagnosticTiming()].add(ms) }
            if [.applicationUnexpectedExit, .applicationCrashReported, .applicationHangReported].contains(r.event) { crashes[r.event.rawValue, default: 0] += max(0,min(r.code ?? 1,1_000_000)) }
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
        try PrivateFile.write(Data(("Portlane diagnostic report. \(count) retained structured events; \(errorsOnly) errors; \(warnings) warnings; \(malformed) malformed records omitted. No credentials, endpoints, terminal output, commands or file names are collected.\n" + issues.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: "\n") + "\n").utf8), to: directory.appendingPathComponent("report-summary.txt"))
        try PrivateFile.write(encoder.encode(performance), to: directory.appendingPathComponent("performance.json"))
        try PrivateFile.write(encoder.encode(crashes), to: directory.appendingPathComponent("crash-summary.json"))
        try PrivateFile.write(encoder.encode(health), to: directory.appendingPathComponent("health-check.json"))
        try PrivateFile.write(encoder.encode(configuration), to: directory.appendingPathComponent("configuration-summary.json"))
    }
    public static func line(_ r: DiagnosticRecord, timestamp: ISO8601DateFormatter = ISO8601DateFormatter()) -> String {
        "\(timestamp.string(from: r.date))  \(r.level.consoleTitle)  \(r.event.component.uppercased())  \(r.event.message) [\(r.event.rawValue)]" + (r.code.map { " (code \($0))" } ?? "") + (r.sessionID.map { " [session \($0.uuidString)]" } ?? "") + (r.operationID.map { " [operation \($0.uuidString)]" } ?? "") + (r.durationMS.map { " (\($0) ms)" } ?? "") + (r.attempt.map { " (attempt \($0))" } ?? "") + (r.selectedRow.map { " (selected row \($0))" } ?? "")
    }
}
