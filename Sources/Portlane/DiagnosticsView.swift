import SwiftUI
import Combine
import AppKit
import PortlaneCore
import UniformTypeIdentifiers
import os
import MetricKit

final class Diagnostics {
    static let shared = Diagnostics()
    let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Portlane/Diagnostics", isDirectory: true)
    private let queue = DispatchQueue(label: "\(ApplicationIdentity.bundleIdentifier).diagnostics")
    private let exportQueue = DispatchQueue(label: "\(ApplicationIdentity.bundleIdentifier).diagnostics.export", qos: .utility)
    private let store: DiagnosticStore
    private let maintenance: DispatchSourceTimer
    private let errorLock = NSLock()
    private let nativeLog = Logger(subsystem: ApplicationIdentity.bundleIdentifier, category: "Diagnostics")
    let signposter = OSSignposter(subsystem: ApplicationIdentity.bundleIdentifier, category: "Operations")
    private let watchdogQueue = DispatchQueue(label: "\(ApplicationIdentity.bundleIdentifier).diagnostics.watchdog", qos: .utility)
    private var watchdog: DispatchSourceTimer?
    private var pressure: DispatchSourceMemoryPressure?
    private var pendingPing: TimeInterval?
    private var stallReported = false
    private var markerActive = false
    private var runStarted = false
    private var metricSubscriber: PortlaneMetricSubscriber?
    private var recent: [DiagnosticRateKey: TimeInterval] = [:]
    private var queued = 0
    private var dropped = 0
    private var lastCorruptionCount = 0
    private var writeError = false
    var failed: Bool { errorLock.lock(); defer { errorLock.unlock() }; return writeError }

    private init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Portlane/Diagnostics", isDirectory: true)
        let days = UserDefaults.standard.object(forKey: "diagnosticRetentionDays") as? Int ?? DiagnosticRetention.defaultDays
        store = DiagnosticStore(directory: dir, retention: DiagnosticRetention.interval(days))
        maintenance = DispatchSource.makeTimerSource(queue: queue)
        maintenance.schedule(deadline: .now() + 3600, repeating: .seconds(3600), leeway: .seconds(60))
        maintenance.setEventHandler { [weak self] in self?.applyPolicy(); self?.checkCorruption() }
        maintenance.resume()
    }
    private func setFailed(_ value: Bool) {
        errorLock.lock(); writeError = value; errorLock.unlock()
        if value, DiagnosticPreferences.enabled() { nativeLog.error("diagnosticsWriteFailed") }
    }
    // Called after the exclusive workspace lock is acquired. No raw crash payload is persisted.
    func beginRun() {
        guard !runStarted else {return};runStarted=true
        queue.async {
            if DiagnosticPreferences.enabled() && DiagnosticPreferences.termination() {
                do {
                    try self.store.prepareDirectory()
                    let previous = try DiagnosticLifecycleMarker(directory: self.directory).begin()
                    self.markerActive = true
                    if previous { self.record(.applicationUnexpectedExit,.warning) }
                } catch { self.setFailed(true) }
            } else { try? DiagnosticLifecycleMarker(directory: self.directory).end() }
        }
        updateMetricSubscription()
        startWatchdog()
    }
    private func updateMetricSubscription() {
        if DiagnosticPreferences.enabled() && DiagnosticPreferences.termination() {
            if metricSubscriber == nil {
                let subscriber=PortlaneMetricSubscriber();metricSubscriber=subscriber;MXMetricManager.shared.add(subscriber)
            }
        } else if let subscriber=metricSubscriber { MXMetricManager.shared.remove(subscriber);metricSubscriber=nil }
    }
    func updateDetectionPolicy() {
        guard runStarted else {return}
        updateMetricSubscription()
        queue.async {
            do {
                if DiagnosticPreferences.enabled() && DiagnosticPreferences.termination() {
                    if !self.markerActive {try self.store.prepareDirectory();_ = try DiagnosticLifecycleMarker(directory:self.directory).begin();self.markerActive=true}
                } else if self.markerActive {try DiagnosticLifecycleMarker(directory:self.directory).end();self.markerActive=false}
            } catch {self.setFailed(true)}
        }
    }
    func endRun() {
        runStarted=false
        watchdog?.cancel(); pressure?.cancel()
        if let subscriber = metricSubscriber { MXMetricManager.shared.remove(subscriber);metricSubscriber=nil }
        queue.sync {
            if markerActive { do { try DiagnosticLifecycleMarker(directory: directory).end() } catch { setFailed(true) } }
            markerActive = false
        }
    }
    private func startWatchdog() {
        guard watchdog == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: watchdogQueue)
        timer.schedule(deadline: .now()+2, repeating: .milliseconds(500), leeway: .milliseconds(100))
        timer.setEventHandler { [weak self] in self?.pingMain() }
        watchdog = timer; timer.resume()
        let source = DispatchSource.makeMemoryPressureSource(eventMask: [.warning,.critical], queue: watchdogQueue)
        source.setEventHandler { [weak self] in
            guard let self, DiagnosticPreferences.performance() else { return }
            self.record(.performanceMemoryPressure,.warning)
        }
        pressure = source; source.resume()
    }
    private func pingMain() {
        guard DiagnosticPreferences.enabled(), DiagnosticPreferences.performance() else { pendingPing=nil;stallReported=false;return }
        let now=ProcessInfo.processInfo.systemUptime
        if let pending = pendingPing {
            if now-pending >= 2 && !stallReported { stallReported=true;record(.performanceMainStall,.warning,durationMS:Int((now-pending)*1000)) }
            return
        }
        pendingPing=now
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.watchdogQueue.async {
                guard self.pendingPing == now else { return }
                if self.stallReported { self.record(.performanceMainRecovered,.info,durationMS:Int((ProcessInfo.processInfo.systemUptime-now)*1000)) }
                self.pendingPing=nil;self.stallReported=false
            }
        }
    }
    private func checkCorruption() {
        guard DiagnosticPreferences.enabled() else {return}
        do { let count=try store.malformedCount(); if count > 0 && count != lastCorruptionCount { record(.diagnosticsMalformedRecords,.warning,code:count) };lastCorruptionCount=count }
        catch {setFailed(true)}
    }
    private func applyPolicy() {
        let days = UserDefaults.standard.object(forKey: "diagnosticRetentionDays") as? Int ?? DiagnosticRetention.defaultDays
        do { try store.setRetention(DiagnosticRetention.interval(days)) }
        catch { setFailed(true) }
    }
    func record(_ event: DiagnosticEvent, _ level: LogLevel = .info, code: Int? = nil, sessionID: UUID? = nil, operationID: UUID? = nil, durationMS: Int? = nil, attempt: Int? = nil, selectedRow: Int? = nil) {
        guard DiagnosticPreferences.enabled(), level.rawValue <= DiagnosticPreferences.level().rawValue else { return }
        let record = DiagnosticRecord(level: level, event: event, code: code, sessionID: sessionID, operationID: operationID, durationMS: durationMS, attempt: attempt, selectedRow: selectedRow)
        errorLock.lock()
        if queued >= 4096 { dropped += 1; errorLock.unlock(); return }
        queued += 1; errorLock.unlock()
        queue.async {
            defer { self.errorLock.lock(); self.queued -= 1; self.errorLock.unlock() }
            let now=ProcessInfo.processInfo.systemUptime
            if (level == .warning || level == .error), operationID == nil {
                let key=DiagnosticRateKey(event:event,sessionID:sessionID,code:code)
                if let last=self.recent[key],now-last < 10 { return }
                if self.recent.count >= 1024 { self.recent=self.recent.filter { now-$0.value < 10 }; if self.recent.count >= 1024 {self.recent.removeAll()} }
                self.recent[key]=now
            }
            switch level {
            case .error: self.nativeLog.error("\(event.rawValue, privacy: .public)")
            case .warning: self.nativeLog.warning("\(event.rawValue, privacy: .public)")
            case .info: self.nativeLog.info("\(event.rawValue, privacy: .public)")
            case .debug,.trace: self.nativeLog.debug("\(event.rawValue, privacy: .public)")
            }
            self.errorLock.lock(); let lost=self.dropped; self.dropped=0; self.errorLock.unlock()
            do {
                if lost > 0 { do {try self.store.append(.init(level:.warning,event:.diagnosticsRecordsDropped,code:lost))} catch { self.errorLock.lock();self.dropped += lost;self.errorLock.unlock();throw error } }
                try self.store.append(record)
                if self.failed { try self.store.append(.init(level:.warning,event:.diagnosticsWriteFailed)); self.setFailed(false) }
            } catch { self.setFailed(true) }
        }
    }
    func runChecks(workspace: [String: String], _ completion: @escaping ([String: String]) -> Void) {
        let started=ProcessInfo.processInfo.systemUptime
        queue.async {
            let checks=self.localChecks().merging(workspace) { _, value in value }
            if checks["Settings Validation"] == "Failed" {self.record(.settingsValidationFailed,.warning)}
            self.record(.diagnosticsSelfTest,checks.values.contains("Failed") ? .warning : .info,durationMS:Int((ProcessInfo.processInfo.systemUptime-started)*1000))
            let ping=ProcessInfo.processInfo.systemUptime
            DispatchQueue.main.async {
                let latency=Int((ProcessInfo.processInfo.systemUptime-ping)*1000)
                var completed=checks
                completed["Application Responsiveness"]=latency >= 2000 ? "Delayed · \(latency) ms" : "Passed · \(latency) ms"
                completion(completed)
            }
        }
    }
    private func localChecks() -> [String: String] {
        let fm=FileManager.default, root=directory.deletingLastPathComponent(), defaults=UserDefaults.standard
        var result: [String: String]=[:]
        result["OpenSSH Availability"]=fm.isExecutableFile(atPath:"/usr/bin/ssh") ? "Passed":"Failed"
        result["SFTP Availability"]=fm.isExecutableFile(atPath:"/usr/bin/ssh") ? "Transport Available · Not Connected":"Failed"
        result["Diagnostic Storage"]=(try? store.storageBytes()) != nil && !failed ? "Readable · No Known Write Error":"Failed"
        result["Diagnostic Record Integrity"]=(try? store.malformedCount()).map { $0 == 0 ? "Passed":"Failed" } ?? "Failed"
        result["Settings Validation"]=ConfigurationReset.invalidPreferenceCount(defaults:defaults) == 0 ? "Passed":"Failed"
        let workspace=root.appendingPathComponent("hosts.json")
        if !fm.fileExists(atPath:workspace.path) { result["Workspace File Integrity"]="Skipped · No Saved Workspace" }
        else if let size=try? workspace.resourceValues(forKeys:[.fileSizeKey]).fileSize,size <= 10_000_000 { result["Workspace File Integrity"]=(try? Transfer.decode(Data(contentsOf:workspace),format:.json)) != nil ? "Passed":"Failed" }
        else { result["Workspace File Integrity"]="Skipped · Size Limit" }
        result["Credential Vault Integrity"]=LocalVault.diagnosticEnvelopeStatus(root:root)
        result["Shortcut Conflicts"]=ConfigurationReset.shortcutsValid(defaults:defaults) ? "Passed":"Failed"
        result["Session Lifecycle"]="Skipped · Requires Live Connection"
        result["Application Responsiveness"] = DiagnosticPreferences.performance() && DiagnosticPreferences.enabled() ? "See Watchdog Events" : "Skipped · Detection Off"
        return result
    }
    func prune() { queue.async { self.applyPolicy(); self.checkCorruption() } }
    func flush() { queue.sync {} }
    func records(limit: Int = 2000) -> [DiagnosticRecord] { queue.sync { store.records(limit: limit) } }
    func preview(_ completion: @escaping ([DiagnosticRecord], Bool) -> Void) {
        queue.async {
            let records: [DiagnosticRecord]
            do { records = try self.store.previewRecords() }
            catch { self.setFailed(true); records = [] }
            let failed = self.failed
            DispatchQueue.main.async { completion(records, failed) }
        }
    }
    func storage(_ completion: @escaping (Int, Bool) -> Void) {
        queue.async {
            self.applyPolicy()
            let bytes: Int
            do { bytes = try self.store.storageBytes() } catch { self.setFailed(true); bytes = 0 }
            let failed = self.failed
            DispatchQueue.main.async { completion(bytes, failed) }
        }
    }
    func clear(_ completion: @escaping (Bool) -> Void) {
        queue.async {
            let success: Bool
            do { try self.store.clear(); self.setFailed(false); success = true } catch { self.setFailed(true); success = false }
            DispatchQueue.main.async { completion(success) }
        }
    }
    func openDirectory(_ completion: @escaping (Bool) -> Void) {
        queue.async {
            let success: Bool
            do { try self.store.prepareDirectory(); success = true } catch { success = false }
            DispatchQueue.main.async { completion(success && NSWorkspace.shared.open(self.directory)) }
        }
    }
    // Stage the full report on the logging queue (consistent snapshot), then compress on
    // a separate worker so neither the UI nor subsequent log writes wait for ditto.
    func exportAll(to url: URL, workspace: [String: String], completion: @escaping (Bool) -> Void) {
        queue.async {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("portlane-report-" + UUID().uuidString, isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
                self.applyPolicy()
                let payload = root.appendingPathComponent("report", isDirectory: true)
                try FileManager.default.createDirectory(at: payload, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
                try self.writeReport(to: payload, workspace: workspace)
                self.exportQueue.async {
                    defer { try? FileManager.default.removeItem(at: root) }
                    let success: Bool
                    do {
                        let archive = root.appendingPathComponent("report.zip")
                        let process = Process(); process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                        process.arguments = ["-c", "-k", payload.path, archive.path]
                        process.standardError = FileHandle.nullDevice
                        try process.run(); process.waitUntilExit()
                        guard process.terminationStatus == 0 else { throw HostError.invalid("Could Not Create Diagnostic ZIP.") }
                        try PrivateFile.write(Data(contentsOf: archive), to: url)
                        success = true
                    } catch { success = false }
                    DispatchQueue.main.async { completion(success) }
                }
            } catch {
                try? FileManager.default.removeItem(at: root)
                DispatchQueue.main.async { completion(false) }
            }
        }
    }
    private func writeReport(to directory: URL, workspace: [String: String]) throws {
        #if arch(arm64)
        let architecture = "arm64"
        #else
        let architecture = "x86_64"
        #endif
        let system = ["version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unknown", "build": Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "Unknown", "macOS": ProcessInfo.processInfo.operatingSystemVersionString, "architecture": architecture]
        let defaults=UserDefaults.standard
        let configuration=["diagnosticsEnabled":String(DiagnosticPreferences.enabled()),"logLevel":DiagnosticPreferences.level().title,"performanceDetection":String(DiagnosticPreferences.performance()),"terminationDetection":String(DiagnosticPreferences.termination()),"retentionDays":String(DiagnosticRetention.days(defaults.object(forKey:"diagnosticRetentionDays") as? Int ?? 7)),"lightTheme":String(InterfaceThemePreference.isLight()),"transferDisplay":SFTPTransferDisplay(stored:defaults.string(forKey:SFTPTransferDisplay.storageKey)).rawValue]
        try PortlaneCore.DiagnosticReport.write(store: store, to: directory, system: system, health: localChecks().merging(workspace) { _, value in value }, configuration: configuration)
    }

}

private struct DiagnosticRateKey: Hashable { let event: DiagnosticEvent; let sessionID: UUID?; let code: Int? }
private final class PortlaneMetricSubscriber: NSObject, MXMetricManagerSubscriber {
    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        guard DiagnosticPreferences.enabled(), DiagnosticPreferences.termination() else { return }
        for payload in payloads {
            if let count=payload.crashDiagnostics?.count, count > 0 { Diagnostics.shared.record(.applicationCrashReported,.error,code:count,operationID:UUID()) }
            if let count=payload.hangDiagnostics?.count, count > 0 { Diagnostics.shared.record(.applicationHangReported,.warning,code:count,operationID:UUID()) }
        }
    }
}
struct DiagnosticsPreferences: View {
    @ObservedObject var state: AppState
    @AppStorage("diagnosticEnabled") private var enabled = true
    @AppStorage("diagnosticLevel") private var level = LogLevel.info.rawValue
    @AppStorage(DiagnosticPreferences.performanceKey) private var performance = true
    @AppStorage(DiagnosticPreferences.terminationKey) private var termination = true
    @State private var results: [String: String] = [:]
    @State private var checking = false
    @State private var showResults = false
    @AppStorage("diagnosticRetentionDays") private var retention = DiagnosticRetention.defaultDays
    @State private var showing = false
    @State private var clearing = false
    @State private var busy = false
    @State private var loading = false
    @State private var bytes = 0
    @State private var failed = false
    @State private var notice: String?
    @State private var noticeError = false
    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Toggle(isOn: $enabled) {
                    Text("Enable Diagnostic Logging").fontWeight(.medium)
                }
                .toggleStyle(PortlaneCheckboxStyle())
                .accessibilityHint("Record important application events and errors.")
                .onChange(of: enabled) { _, value in
                    if value { Diagnostics.shared.record(.loggingEnabled) }
                    Diagnostics.shared.updateDetectionPolicy()
                    refresh()
                }
                Text("Record important application events and errors.")
                    .font(.caption).foregroundStyle(.secondary)
                    .padding(.leading, FormMetrics.checkboxSize + FormMetrics.checkboxSpacing)
                    .accessibilityHidden(true)
            }
            PortlaneSurfaceDivider()
            Toggle("Enable Debug Logging", isOn: Binding(get: { level >= LogLevel.debug.rawValue }, set: { level = $0 ? LogLevel.debug.rawValue : LogLevel.info.rawValue })).toggleStyle(PortlaneCheckboxStyle()).disabled(!enabled)
            Toggle("Detect Performance Issues", isOn: $performance).toggleStyle(PortlaneCheckboxStyle()).disabled(!enabled)
            Toggle("Detect Unexpected Termination", isOn: $termination).toggleStyle(PortlaneCheckboxStyle()).disabled(!enabled).onChange(of:termination) { _,_ in Diagnostics.shared.updateDetectionPolicy() }
            HStack {
                Text("Log Level"); Spacer()
                FormChoice(title: "Log Level", selection: $level, options: LogLevel.allCases.map { ($0.rawValue, $0.title) })
                    .frame(width: 180).disabled(!enabled)
            }
            PortlaneSurfaceDivider()
            HStack {
                Text("Keep Logs For"); Spacer()
                FormChoice(title: "Keep Logs For", selection: $retention, options: DiagnosticRetention.choices.map { ($0, $0 == 1 ? "1 Day" : "\($0) Days") })
                    .frame(width: 180)
            }.onChange(of: retention) { _, _ in Diagnostics.shared.prune(); refresh() }
            PortlaneSurfaceDivider()
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Application Logs").fontWeight(.medium)
                    Text(enabled ? "Diagnostic Logging Enabled" : "Diagnostic Logging Disabled").font(.caption).foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    Button("View Logs") { showing = true }
                    Button("Run Diagnostics") {
                        checking=true
                        Diagnostics.shared.runChecks(workspace:state.diagnosticHealth()) { checks in results=checks;checking=false;showResults=true }
                    }.disabled(checking)
                    Button("Open Logs Folder") {
                        Diagnostics.shared.openDirectory { success in
                            if !success { report("Could Not Open Logs Folder.", error: true) }
                        }
                    }
                }
            }
            PortlaneSurfaceDivider()
            HStack {
                Text("Log Storage"); Spacer()
                Text("\(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)) / 50 MB").monospacedDigit()
            }.font(.caption).foregroundStyle(.secondary)
            PortlaneSurfaceDivider()
            HStack {
                Button("Clear Logs") { clearing = true }.foregroundStyle(Color.red).disabled(busy || (bytes == 0 && !failed))
                Spacer()
                if busy { ProgressView().controlSize(.small) }
                Button("Export Debug Report", action: export).portlanePrimaryAction().disabled(busy)
            }
            Text("Logs are stored locally. Passwords, private keys, terminal input/output, hostnames, usernames and file paths are excluded. macOS manages its own unified log retention.")
                .font(.caption).foregroundStyle(.secondary)
            if failed { Text("A diagnostic storage operation failed. Check local storage permissions.").font(.caption).foregroundStyle(.red) }
            if let notice { Text(notice).font(.caption).foregroundStyle(noticeError ? Color.red : Color.secondary) }
        }
        .buttonStyle(PortlaneButtonStyle(height: FormMetrics.height))
        .onAppear {
            retention = DiagnosticRetention.days(retention)
            if LogLevel(rawValue: level) == nil { level = LogLevel.info.rawValue }
            refresh()
        }
        .onReceive(timer) { _ in refresh() }
        .sheet(isPresented: $showing, onDismiss: refresh) { DiagnosticLogViewer() }
        .sheet(isPresented: $showResults) {
            VStack(alignment:.leading,spacing:12) {
                PortlanePopupHeader("Diagnostic Results")
                ForEach(results.keys.sorted(),id:\.self) { key in
                    HStack { Text(key); Spacer(); Text(results[key] ?? "Unavailable").foregroundStyle(.secondary) }
                }
                PortlaneSurfaceDivider()
                HStack { Spacer(); Button("Done") {showResults=false}.portlanePrimaryAction() }
            }.padding(PortlanePopupDesign.padding).frame(width:560).portlaneSheetSurface()
        }
        .sheet(isPresented: $clearing) {
            PortlaneConfirmationDialog(title: "Clear Logs?", message: "Delete all local diagnostic records? New events can still be recorded while logging is enabled.", confirmTitle: "Clear", destructive: true, cancel: { clearing = false }, confirm: {
                clearing = false; busy = true
                Diagnostics.shared.clear { success in
                    busy = false; report(success ? "Logs Cleared." : "Could Not Clear Diagnostic Logs.", error: !success); refresh()
                }
            })
        }
    }
    private func refresh() {
        guard !loading else { return }; loading = true
        Diagnostics.shared.storage { size, error in bytes = size; failed = error; loading = false }
    }
    private func report(_ message: String, error: Bool) { notice = message; noticeError = error }
    private func export() {
        let panel = NSSavePanel(); panel.nameFieldStringValue = "Portlane-Diagnostics.zip"; panel.allowedContentTypes = [.zip]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        busy = true; notice = nil
        Diagnostics.shared.exportAll(to: url, workspace:state.diagnosticHealth()) { success in
            busy = false; report(success ? "Debug Report Exported." : "Could Not Export Debug Report.", error: !success); refresh()
        }
    }
}

private enum DiagnosticSeverity: String, CaseIterable {
    case all = "All", errors = "Errors", warnings = "Warnings", info = "Info", debug = "Debug", trace = "Trace"
    func matches(_ level: LogLevel) -> Bool {
        switch self { case .all: return true; case .errors: return level == .error; case .warnings: return level == .warning; case .info: return level == .info; case .debug: return level == .debug; case .trace: return level == .trace }
    }
}

struct DiagnosticLogViewer: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(InterfaceThemePreference.key) private var light = InterfaceThemePreference.defaultLight
    @AppStorage("accentColor") private var accent = "54DFBB"
    @AppStorage("diagnosticEnabled") private var enabled = true
    @State private var records: [DiagnosticRecord] = []
    @State private var filter = ""
    @State private var component = "All Components"
    @State private var severity = DiagnosticSeverity.all
    @State private var live = true
    @State private var follow = true
    @State private var loading = false
    @State private var failed = false
    @State private var copied = false
    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()
    private let components = ["All Components", "Application", "SSH", "Serial", "SFTP", "Vault", "Terminal", "Workspace", "Monitoring", "Interface", "Settings", "Performance", "Diagnostics"]
    private var palette: DiagnosticConsolePalette { .init(light: light) }
    private var filtered: [DiagnosticRecord] {
        let timestamp=ISO8601DateFormatter()
        return records.filter { r in
            (component == "All Components" || r.event.component == component) && severity.matches(r.level) &&
            (filter.isEmpty || r.event.message.localizedCaseInsensitiveContains(filter) || PortlaneCore.DiagnosticReport.line(r,timestamp:timestamp).localizedCaseInsensitiveContains(filter))
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                PortlanePopupHeader("Application Logs")
                Spacer()
                PortlaneStatusIndicator(color: live && enabled ? Chrome(light: light, accent: accent).green : Color.secondary)
                Text(!enabled ? "Logging Disabled" : (live ? "Live Preview" : "Paused")).font(.caption).foregroundStyle(.secondary)
                Button(live ? "Pause" : "Resume") {
                    live.toggle(); if live { refresh() }
                }.disabled(!enabled)
            }
            TextField("Search Logs", text: $filter).portlaneField()
            HStack(spacing: 4) {
                ForEach(DiagnosticSeverity.allCases, id: \.self) { item in
                    Button { severity = item } label: {
                        Text(item.rawValue).font(.system(size: 12, weight: severity == item ? .semibold : .regular))
                            .foregroundStyle(severity == item ? Color.primary : Color.secondary)
                            .padding(.horizontal, 11).frame(height: 28)
                            .background(severity == item ? Color.primary.opacity(0.10) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                    }.buttonStyle(.plain).accessibilityAddTraits(severity == item ? .isSelected : [])
                }
                Spacer()
                FormChoice(title: "Component", selection: $component, options: components.map { ($0, $0) }).frame(width: 160)
            }
            HStack(spacing:16) {
                Text("\(records.filter{$0.level == .error}.count) Errors").foregroundStyle(Color.red)
                Text("\(records.filter{$0.level == .warning}.count) Warnings").foregroundStyle(Color.orange)
                Text("\(records.count) Events").foregroundStyle(.secondary)
                Spacer()
            }.font(.caption)
            console(filtered)
            HStack {
                Text("\(filtered.count) of \(records.count) Events · Latest 2,000").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Toggle("Auto-Scroll", isOn: $follow).toggleStyle(PortlaneCheckboxStyle())
            }
            if failed { Text("A diagnostic storage operation failed. Check local storage permissions.").font(.caption).foregroundStyle(.red) }
            PortlaneSurfaceDivider()
            HStack {
                if copied { Text("Logs Copied.").font(.caption).foregroundStyle(.secondary) }
                Spacer()
                Button("Copy Logs", action: copy).disabled(filtered.isEmpty)
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }.padding(PortlanePopupDesign.padding).frame(width: 720, height: 560)
            .buttonStyle(PortlaneButtonStyle(height: FormMetrics.height))
            .portlaneSheetSurface()
            .onAppear { refresh() }
            .onChange(of: enabled) { _, _ in
                // A disabled logger cannot be paused. Retained logs remain readable.
                live = true; refresh()
            }
            .onReceive(timer) { _ in if live { refresh() } }
            .onChange(of: filter) { _, _ in copied = false }
            .onChange(of: severity) { _, _ in copied = false }
            .onChange(of: component) { _, _ in copied = false }
    }
    private func console(_ visible: [DiagnosticRecord]) -> some View {
        ScrollViewReader { proxy in
            ZStack {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 9) {
                        ForEach(Array(visible.enumerated()), id: \.offset) { _, r in
                            DiagnosticLogRow(record: r, palette: palette)
                        }
                        Color.clear.frame(height: 1).id("log-end").accessibilityHidden(true)
                    }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
                }
                if visible.isEmpty {
                    Text(records.isEmpty ? "No Logs Recorded" : "No Matching Logs")
                        .font(.system(size: 13)).foregroundStyle(uiColor(palette.muted))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .allowsHitTesting(false)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(uiColor(palette.background), in: RoundedRectangle(cornerRadius: 6))
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Chrome(light: light).border, lineWidth: 1).allowsHitTesting(false))
            .onChange(of: visible) { _, _ in if follow { proxy.scrollTo("log-end", anchor: .bottom) } }
            .onChange(of: follow) { _, value in if value { proxy.scrollTo("log-end", anchor: .bottom) } }
        }
    }
    private func refresh() {
        guard !loading else { return }; loading = true
        Diagnostics.shared.preview { new, error in
            loading = false; if live { if records != new { copied = false; records = new }; failed = error }
        }
    }
    private func copy() {
        let timestamp = ISO8601DateFormatter();timestamp.formatOptions = [.withInternetDateTime,.withFractionalSeconds]
        NSPasteboard.general.clearContents()
        copied = NSPasteboard.general.setString(filtered.map { PortlaneCore.DiagnosticReport.line($0, timestamp: timestamp) }.joined(separator: "\n"), forType: .string)
    }
}

private struct DiagnosticLogRow: View {
    let record: DiagnosticRecord
    let palette: DiagnosticConsolePalette
    private var severityColor: Color { uiColor(palette.severity(record.level)) }
    private var mutedColor: Color { uiColor(palette.muted) }
    private var timestampText: String {
        let time: String = record.date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).second(.twoDigits))
        let fraction: Double = record.date.timeIntervalSince1970.truncatingRemainder(dividingBy: 1)
        let milliseconds: Int = Int((fraction * 1000).rounded(.down))
        let suffix: String = String(format: ".%03d", milliseconds)
        return time + suffix
    }
    private var messageText: String {
        var message = record.event.message
        if let code = record.code { message += " (Code \(code))" }
        if let duration = record.durationMS { message += " · \(duration) ms" }
        if let attempt = record.attempt { message += " · Attempt \(attempt)" }
        if let row = record.selectedRow { message += " · Selected Row \(row)" }
        return message
    }
    private var timestampView: some View {
        Text(timestampText)
            .monospacedDigit()
            .foregroundStyle(mutedColor)
            .help(record.date.formatted(date: .abbreviated, time: .complete))
    }
    private var header: some View {
        HStack(spacing: 8) {
            timestampView
            Text(record.level.consoleTitle).fontWeight(.medium).foregroundStyle(severityColor)
            Text(record.event.component.uppercased()).foregroundStyle(mutedColor)
            if let id = record.sessionID {
                Text(String(id.uuidString.prefix(8)))
                    .foregroundStyle(mutedColor)
                    .help(id.uuidString)
                    .accessibilityLabel("Session " + id.uuidString)
            }
        }.font(.system(size: 11, design: .monospaced))
    }
    private var messageView: some View {
        Text(messageText)
            .font(.system(size: 13))
            .foregroundStyle(uiColor(palette.foreground))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            header
            messageView
        }
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
