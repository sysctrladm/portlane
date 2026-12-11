import Foundation
import XCTest
@testable import PortlaneCore

final class DiagnosticHealthTests: XCTestCase {
    func testDefaultsAndExplicitOptOut() throws {
        let suite="portlane-diagnostics-test-"+UUID().uuidString
        let d=try XCTUnwrap(UserDefaults(suiteName:suite));defer{d.removePersistentDomain(forName:suite)}
        XCTAssertTrue(DiagnosticPreferences.enabled(d));XCTAssertEqual(DiagnosticPreferences.level(d),.info)
        XCTAssertTrue(DiagnosticPreferences.performance(d));XCTAssertTrue(DiagnosticPreferences.termination(d))
        d.set(false,forKey:"diagnosticEnabled");d.set(false,forKey:DiagnosticPreferences.performanceKey);d.set(false,forKey:DiagnosticPreferences.terminationKey)
        XCTAssertFalse(DiagnosticPreferences.enabled(d));XCTAssertFalse(DiagnosticPreferences.performance(d));XCTAssertFalse(DiagnosticPreferences.termination(d))
        d.set(LogLevel.trace.rawValue,forKey:"diagnosticLevel");XCTAssertEqual(DiagnosticPreferences.level(d),.trace)
        d.set(99,forKey:"diagnosticLevel");XCTAssertEqual(DiagnosticPreferences.level(d),.info)
        XCTAssertEqual(ConfigurationReset.invalidPreferenceCount(defaults:d),1)
    }
    func testMonitoringTransitionsAndRecovery() {
        var health=DiagnosticSampleHealth()
        XCTAssertNil(health.observe(available:true));XCTAssertEqual(health.observe(available:false),.monitorSampleFailed)
        XCTAssertNil(health.observe(available:false));XCTAssertEqual(health.observe(available:false),.monitorStale)
        for _ in 0..<100 {XCTAssertNil(health.observe(available:false))}
        XCTAssertEqual(health.observe(available:true),.monitorRecovered);XCTAssertEqual(health.failures,0)
        XCTAssertNil(health.observe(available:true));XCTAssertEqual(health.observe(available:false),.monitorSampleFailed)
    }
    func testLifecycleMarker() throws {
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true);defer{try? FileManager.default.removeItem(at:dir)}
        let marker=DiagnosticLifecycleMarker(directory:dir)
        XCTAssertFalse(try marker.begin());XCTAssertTrue(try marker.begin());try marker.end();try marker.end();XCTAssertFalse(try marker.begin())
    }
    func testBackwardCompatibilityAndNumericContext() throws {
        let old=Data("{\"date\":0,\"level\":2,\"event\":\"applicationStarted\"}".utf8)
        let record=try JSONDecoder().decode(DiagnosticRecord.self,from:old)
        XCTAssertNil(record.operationID);XCTAssertNil(record.timestampMS);XCTAssertNil(record.durationMS)
        let new=DiagnosticRecord(date:Date(timeIntervalSince1970:100.125),level:.error,event:.sftpTransferFailed,code:3,sessionID:UUID(),operationID:UUID(),durationMS:21,attempt:2,selectedRow:4)
        XCTAssertEqual(new.timestampMS,100125);XCTAssertEqual(try JSONDecoder().decode(DiagnosticRecord.self,from:JSONEncoder().encode(new)),new)
        XCTAssertEqual(DiagnosticErrorCode.sftp(SFTPError.status(3,"sensitive text")),3)
        XCTAssertNil(DiagnosticErrorCode.sftp(SFTPError.protocolError("sensitive text")))
    }
    func testCorruptionAndExport() throws {
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true);defer{try? FileManager.default.removeItem(at:dir)}
        let store=DiagnosticStore(directory:dir)
        try store.append(.init(level:.info,event:.sftpTransferCompleted,durationMS:120))
        try store.append(.init(level:.info,event:.sftpTransferCompleted,durationMS:230))
        try store.append(.init(level:.warning,event:.applicationUnexpectedExit))
        try Data("private-raw-malformed\n".utf8).write(to:dir.appendingPathComponent("events-malformed.jsonl"))
        XCTAssertEqual(try store.malformedCount(),1)
        let report=dir.appendingPathComponent("report");try FileManager.default.createDirectory(at:report,withIntermediateDirectories:false)
        try DiagnosticReport.write(store:store,to:report,system:[:])
        let timings=try JSONDecoder().decode([String:DiagnosticTiming].self,from:Data(contentsOf:report.appendingPathComponent("performance.json")))
        XCTAssertEqual(timings["sftpTransferCompleted"]?.count,2);XCTAssertEqual(timings["sftpTransferCompleted"]?.totalMS,350);XCTAssertEqual(timings["sftpTransferCompleted"]?.maximumMS,230)
        let summary=try String(contentsOf:report.appendingPathComponent("report-summary.txt"),encoding:.utf8);XCTAssertTrue(summary.contains("1 malformed"))
        for file in try FileManager.default.contentsOfDirectory(at:report,includingPropertiesForKeys:nil) {XCTAssertFalse(try String(contentsOf:file,encoding:.utf8).contains("private-raw-malformed"))}
    }
    func testEmptyPaneRule() {
        XCTAssertTrue(WorkspaceCloseRequest.shouldRemoveEmptyPane(remainingTabs:0,paneCount:2))
        XCTAssertFalse(WorkspaceCloseRequest.shouldRemoveEmptyPane(remainingTabs:0,paneCount:1))
        XCTAssertFalse(WorkspaceCloseRequest.shouldRemoveEmptyPane(remainingTabs:1,paneCount:2))
    }
    func testDarkDisabledContrastAcrossAccents() {
        func linear(_ x:Double)->Double { x <= 0.04045 ? x/12.92 : pow((x+0.055)/1.055,2.4) }
        let ink=linear(InterfacePalette.disabledDarkButtonText), fill=linear(InterfacePalette.disabledDarkButtonFill)
        XCTAssertGreaterThan((ink+0.05)/(fill+0.05),4.5)
        for accent:UInt32 in [0x54DFBB,0x34C759,0x64A8F5,0xB4A0E5,0xE5B567,0xC0C0C0,0xE06C75] {
            let bg=InterfacePalette(light:false).panel,opacity=InterfacePalette.disabledDarkAccentOpacity
            let rgb=[16,8,0].map{linear(Double((accent >> $0)&255)/255*opacity+bg*(1-opacity))}
            let lum=0.2126*rgb[0]+0.7152*rgb[1]+0.0722*rgb[2]
            XCTAssertGreaterThan((ink+0.05)/(lum+0.05),4.5)
        }
    }
}
