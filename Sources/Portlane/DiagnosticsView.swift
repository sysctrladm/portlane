import SwiftUI
import Combine
import AppKit
import PortlaneCore
import UniformTypeIdentifiers

final class Diagnostics {
    static let shared = Diagnostics()
    let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Portlane/Diagnostics", isDirectory: true)
    private let queue = DispatchQueue(label: "com.portlane.diagnostics")
    private let exportQueue = DispatchQueue(label: "com.portlane.diagnostics.export", qos: .utility)
    private let store: DiagnosticStore
    private let maintenance: DispatchSourceTimer
    private let errorLock = NSLock()
    private var writeError = false
    var failed: Bool { errorLock.lock(); defer { errorLock.unlock() }; return writeError }

    private init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Portlane/Diagnostics", isDirectory: true)
        let days = UserDefaults.standard.object(forKey: "diagnosticRetentionDays") as? Int ?? DiagnosticRetention.defaultDays
        store = DiagnosticStore(directory: dir, retention: DiagnosticRetention.interval(days))
        maintenance = DispatchSource.makeTimerSource(queue: queue)
        maintenance.schedule(deadline: .now() + 3600, repeating: .seconds(3600), leeway: .seconds(60))
        maintenance.setEventHandler { [weak self] in self?.applyPolicy() }
        maintenance.resume()
    }
    private func setFailed(_ value: Bool) { errorLock.lock(); writeError = value; errorLock.unlock() }
    private func applyPolicy() {
        let days = UserDefaults.standard.object(forKey: "diagnosticRetentionDays") as? Int ?? DiagnosticRetention.defaultDays
        do { try store.setRetention(DiagnosticRetention.interval(days)) }
        catch { setFailed(true) }
    }
    func record(_ event: DiagnosticEvent, _ level: LogLevel = .info, code: Int? = nil, sessionID: UUID? = nil) {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: "diagnosticEnabled"), level.rawValue <= (defaults.object(forKey: "diagnosticLevel") as? Int ?? LogLevel.debug.rawValue) else { return }
        let record = DiagnosticRecord(level: level, event: event, code: code, sessionID: sessionID)
        queue.async { do { try self.store.append(record); self.setFailed(false) } catch { self.setFailed(true) } }
    }
    func prune() { queue.async { self.applyPolicy() } }
    // Used during application shutdown to flush queued writes.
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
    func exportAll(to url: URL, completion: @escaping (Bool) -> Void) {
        queue.async {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("portlane-report-" + UUID().uuidString, isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
                self.applyPolicy()
                let payload = root.appendingPathComponent("report", isDirectory: true)
                try FileManager.default.createDirectory(at: payload, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
                try self.writeReport(to: payload)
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
    private func writeReport(to directory: URL) throws {
        #if arch(arm64)
        let architecture = "arm64"
        #else
        let architecture = "x86_64"
        #endif
        let system = ["version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.2.25", "macOS": ProcessInfo.processInfo.operatingSystemVersionString, "architecture": architecture]
        try DiagnosticReport.write(store: store, to: directory, system: system)
    }

}

struct DiagnosticsPreferences: View {
    @AppStorage("diagnosticEnabled") private var enabled = false
    @AppStorage("diagnosticLevel") private var level = LogLevel.debug.rawValue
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
                    Text("Enable Debug Logging").fontWeight(.medium)
                }
                .toggleStyle(PortlaneCheckboxStyle())
                .accessibilityHint("Record detailed application activity for troubleshooting.")
                .onChange(of: enabled) { _, value in
                    if value { Diagnostics.shared.record(.loggingEnabled) }
                    refresh()
                }
                Text("Record detailed application activity for troubleshooting.")
                    .font(.caption).foregroundStyle(.secondary)
                    .padding(.leading, FormMetrics.checkboxSize + FormMetrics.checkboxSpacing)
                    .accessibilityHidden(true)
            }
            Divider()
            HStack {
                Text("Log Level"); Spacer()
                FormChoice(title: "Log Level", selection: $level, options: LogLevel.allCases.map { ($0.rawValue, $0.title) })
                    .frame(width: 180).disabled(!enabled)
            }
            Divider()
            HStack {
                Text("Keep Logs For"); Spacer()
                FormChoice(title: "Keep Logs For", selection: $retention, options: DiagnosticRetention.choices.map { ($0, $0 == 1 ? "1 Day" : "\($0) Days") })
                    .frame(width: 180)
            }.onChange(of: retention) { _, _ in Diagnostics.shared.prune(); refresh() }
            Divider()
            HStack(spacing: 10) {
                Image(systemName: "doc.text").font(.system(size: 16)).foregroundStyle(.secondary).frame(width: 20)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Application Logs").fontWeight(.medium)
                    Text(enabled ? "Debug Logging Enabled" : "Debug Logging Disabled").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("View Logs") { showing = true }
            }
            Button { Diagnostics.shared.openDirectory { success in if !success { report("Could Not Open Logs Folder.", error: true) } } } label: {
                HStack(spacing: 10) {
                    Image(systemName: "folder").font(.system(size: 15)).foregroundStyle(.secondary).frame(width: 20)
                    Text("Open Logs Folder"); Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 10)).foregroundStyle(.secondary)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            HStack {
                Text("Log Storage"); Spacer()
                Text("\(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)) / 50 MB").monospacedDigit()
            }.font(.caption).foregroundStyle(.secondary)
            Divider()
            HStack {
                Button("Clear Logs") { clearing = true }.foregroundStyle(Color.red).disabled(busy || (bytes == 0 && !failed))
                Spacer()
                if busy { ProgressView().controlSize(.small) }
                Button("Export Debug Report", action: export).portlanePrimaryAction().disabled(busy)
            }
            Text("Logs are stored locally. Passwords, private keys, terminal input/output, hostnames, usernames and file paths are never recorded.")
                .font(.caption).foregroundStyle(.secondary)
            if failed { Text("A diagnostic storage operation failed. Check local storage permissions.").font(.caption).foregroundStyle(.red) }
            if let notice { Text(notice).font(.caption).foregroundStyle(noticeError ? Color.red : Color.secondary) }
        }
        .buttonStyle(PortlaneButtonStyle(height: FormMetrics.height))
        .onAppear {
            retention = DiagnosticRetention.days(retention)
            if LogLevel(rawValue: level) == nil { level = LogLevel.debug.rawValue }
            refresh()
        }
        .onReceive(timer) { _ in refresh() }
        .sheet(isPresented: $showing, onDismiss: refresh) { DiagnosticLogViewer() }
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
        Diagnostics.shared.exportAll(to: url) { success in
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
    @AppStorage("lightTheme") private var light = false
    @AppStorage("accentColor") private var accent = "54DFBB"
    @AppStorage("diagnosticEnabled") private var enabled = false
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
    private let components = ["All Components", "Application", "SSH", "Serial", "SFTP", "Vault", "Terminal", "Workspace"]
    private var palette: DiagnosticConsolePalette { .init(light: light) }
    private var filtered: [DiagnosticRecord] {
        let timestamp=ISO8601DateFormatter()
        return records.filter { r in
            (component == "All Components" || r.event.component == component) && severity.matches(r.level) &&
            (filter.isEmpty || r.event.message.localizedCaseInsensitiveContains(filter) || DiagnosticReport.line(r,timestamp:timestamp).localizedCaseInsensitiveContains(filter))
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "terminal").font(.system(size: 16))
                Text("Application Logs").font(.title2.weight(.semibold))
                Spacer()
                Circle().fill(live && enabled ? Chrome(light: light, accent: accent).green : Color.secondary).frame(width: 7, height: 7)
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
            console(filtered)
            HStack {
                Text("\(filtered.count) of \(records.count) Events · Latest 2,000").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Toggle("Auto-Scroll", isOn: $follow).toggleStyle(PortlaneCheckboxStyle())
            }
            if failed { Text("A diagnostic storage operation failed. Check local storage permissions.").font(.caption).foregroundStyle(.red) }
            HStack {
                if copied { Text("Logs Copied.").font(.caption).foregroundStyle(.secondary) }
                Spacer()
                Button("Copy Logs", action: copy).disabled(filtered.isEmpty)
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }.padding(20).frame(width: 720, height: 560)
            .buttonStyle(PortlaneButtonStyle(height: FormMetrics.height))
            .portlaneWindowSurface()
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
        let timestamp = ISO8601DateFormatter()
        NSPasteboard.general.clearContents()
        copied = NSPasteboard.general.setString(filtered.map { DiagnosticReport.line($0, timestamp: timestamp) }.joined(separator: "\n"), forType: .string)
    }
}

private struct DiagnosticLogRow: View {
    let record: DiagnosticRecord
    let palette: DiagnosticConsolePalette
    private var severityColor: Color { uiColor(palette.severity(record.level)) }
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Text(record.date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).second(.twoDigits))).monospacedDigit().foregroundStyle(uiColor(palette.muted)).help(record.date.formatted(date: .abbreviated, time: .complete))
                Text(record.level.consoleTitle).fontWeight(.medium).foregroundStyle(severityColor)
                Text(record.event.component.uppercased()).foregroundStyle(uiColor(palette.muted))
                if let id=record.sessionID { Text(String(id.uuidString.prefix(8))).foregroundStyle(uiColor(palette.muted)).help(id.uuidString).accessibilityLabel("Session " + id.uuidString) }
            }.font(.system(size: 11, design: .monospaced))
            Text(record.event.message + (record.code.map { " (Code \($0))" } ?? ""))
                .font(.system(size: 13)).foregroundStyle(uiColor(palette.foreground))
        }.textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
    }
}
