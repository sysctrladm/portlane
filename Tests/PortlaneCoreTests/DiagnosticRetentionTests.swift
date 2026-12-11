import XCTest
@testable import PortlaneCore

final class DiagnosticRetentionTests: XCTestCase {
    private func withStore(_ body: (DiagnosticStore, URL) throws -> Void) throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try body(DiagnosticStore(directory: dir), dir)
    }
    func testRetentionChoicesAndInvalidPreference() {
        XCTAssertEqual(DiagnosticRetention.choices, [1, 3, 7, 14, 30])
        XCTAssertEqual(DiagnosticRetention.defaultDays, 7)
        for days in DiagnosticRetention.choices { XCTAssertEqual(DiagnosticRetention.interval(days), Double(days * 86400)) }
        for invalid in [-1, 0, 2, 999] { XCTAssertEqual(DiagnosticRetention.days(invalid), 7) }
    }
    func testShorteningRetentionPrunesWithoutNewEvents() throws {
        try withStore { store, dir in
            try store.append(.init(level: .info, event: .applicationStarted))
            let file = try XCTUnwrap(FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil).first)
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -2 * 86400)], ofItemAtPath: file.path)
            XCTAssertEqual(store.records().count, 1)
            try store.setRetention(DiagnosticRetention.interval(1))
            XCTAssertTrue(store.records().isEmpty)
            XCTAssertEqual(try store.storageBytes(), 0)
        }
    }
    func testLongerRetentionPreservesEligibleFiles() throws {
        try withStore { store, dir in
            try store.setRetention(DiagnosticRetention.interval(30))
            try store.append(.init(level: .info, event: .applicationStarted))
            let file = try XCTUnwrap(FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil).first)
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -20 * 86400)], ofItemAtPath: file.path)
            XCTAssertEqual(store.records().count, 1)
            try store.setRetention(DiagnosticRetention.interval(14))
            XCTAssertTrue(store.records().isEmpty)
        }
    }
    func testStorageUsageAndClearIgnoreUnrelatedFiles() throws {
        try withStore { store, dir in
            try store.prepareDirectory()
            let other = dir.appendingPathComponent("unrelated.txt")
            try Data("not a log".utf8).write(to: other)
            XCTAssertEqual(try store.storageBytes(), 0)
            try store.append(.init(level: .debug, event: .terminalResized))
            XCTAssertGreaterThan(try store.storageBytes(), 0)
            try store.clear()
            XCTAssertEqual(try store.storageBytes(), 0)
            XCTAssertTrue(FileManager.default.fileExists(atPath: other.path))
        }
    }
    func testCompleteTraversalDoesNotUsePreviewLimit() throws {
        try withStore { store, _ in
            for i in 0..<2005 { try store.append(.init(level: .debug, event: .terminalResized, code: i)) }
            XCTAssertEqual(store.records().count, 2000)
            var codes: [Int] = []
            try store.visitRetainedRecords { if let code = $0.code { codes.append(code) } }
            XCTAssertEqual(codes, Array(0..<2005))
        }
    }
    func testEmptyTraversalAndVisitorFailure() throws {
        try withStore { store, _ in
            var count = 0
            try store.visitRetainedRecords { _ in count += 1 }
            XCTAssertEqual(count, 0)
            try store.append(.init(level: .info, event: .applicationStarted))
            XCTAssertThrowsError(try store.visitRetainedRecords { _ in throw CocoaError(.fileWriteUnknown) })
            XCTAssertEqual(store.records().count, 1)
        }
    }
    func testHumanReadableMessagesUseClosedVocabulary() {
        XCTAssertEqual(DiagnosticEvent.sshStarted.message, "SSH Process Started")
        XCTAssertEqual(DiagnosticEvent.sftpTransferCompleted.message, "SFTP Transfer Completed")
        XCTAssertEqual(DiagnosticEvent.serialConnected.message, "Serial Connected")
        XCTAssertEqual(LogLevel.warning.consoleTitle, "WARN")
        XCTAssertEqual(LogLevel.trace.consoleTitle, "TRACE")
        for event in DiagnosticEvent.allCases { XCTAssertFalse(event.message.isEmpty) }
    }
}

extension DiagnosticRetentionTests {
    func testCompleteReportPayloadAndErrorSubset() throws {
        try withStore { store, dir in
            let report = dir.appendingPathComponent("report", isDirectory: true)
            try FileManager.default.createDirectory(at: report, withIntermediateDirectories: true)
            for i in 0..<2005 {
                try store.append(.init(level: i == 1 ? .warning : i == 2 ? .error : .debug, event: .sshExited, code: i))
            }
            try DiagnosticReport.write(store: store, to: report, system: ["version": "0.2.6"])
            let files = try FileManager.default.contentsOfDirectory(atPath: report.path)
            XCTAssertEqual(Set(files), Set(["portlane.log", "session-events.json", "recent-errors.json", "system-info.json", "report-summary.txt", "performance.json", "crash-summary.json", "health-check.json", "configuration-summary.json"]))
            let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
            let records = try decoder.decode([DiagnosticRecord].self, from: Data(contentsOf: report.appendingPathComponent("session-events.json")))
            let errors = try decoder.decode([DiagnosticRecord].self, from: Data(contentsOf: report.appendingPathComponent("recent-errors.json")))
            XCTAssertEqual(records.compactMap(\.code), Array(0..<2005))
            XCTAssertEqual(errors.compactMap(\.code), [1,2])
            let text = try String(contentsOf: report.appendingPathComponent("portlane.log"), encoding: .utf8)
            XCTAssertEqual(text.split(separator: "\n").count, 2005)
            XCTAssertTrue(text.contains("SSH Process Exited"))
        }
    }
    func testEmptyReportHasValidArrays() throws {
        try withStore { store, dir in
            let report = dir.appendingPathComponent("report", isDirectory: true)
            try FileManager.default.createDirectory(at: report, withIntermediateDirectories: true)
            try DiagnosticReport.write(store: store, to: report, system: [:])
            for name in ["session-events.json", "recent-errors.json"] {
                XCTAssertTrue(try JSONDecoder().decode([DiagnosticRecord].self, from: Data(contentsOf: report.appendingPathComponent(name))).isEmpty)
            }
        }
    }
}
