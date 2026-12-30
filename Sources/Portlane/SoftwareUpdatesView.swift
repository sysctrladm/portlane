import SwiftUI
import AppKit
import PortlaneCore

@MainActor final class SoftwareUpdates: ObservableObject {
    static let shared = SoftwareUpdates()
    static let automaticKey = "updates.automatic"
    static let skippedKey = "updates.skipped"
    @Published private(set) var checking = false
    @Published private(set) var release: SoftwareRelease?
    @Published private(set) var status = "Not yet checked"
    @Published var notice = false
    @Published var details = false
    @Published private(set) var lastChecked = UserDefaults.standard.object(forKey: "updates.lastChecked") as? Date
    private var launched = false
    private var origin: UpdateCheckOrigin = .startup
    var installed: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unknown" }
    var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "Unknown" }
    func startup() {
        guard !launched else { return }
        launched = true
        if UserDefaults.standard.object(forKey: Self.automaticKey) as? Bool ?? true { check(origin: .startup) }
    }
    func check(origin incoming: UpdateCheckOrigin) {
        if incoming != .startup { notice = false }
        if checking {
            origin = origin.merging(incoming)
            return
        }
        origin = incoming
        checking = true
        status = "Checking for updates…"
        Task {
            defer { checking = false; origin = .startup }
            do {
                var request = URLRequest(url: URL(string: "https://api.github.com/repos/sysctrladm/portlane/releases/latest")!, timeoutInterval: 15)
                request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
                request.setValue("Portlane", forHTTPHeaderField: "User-Agent")
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw URLError(.badServerResponse) }
                let latest = try JSONDecoder().decode(SoftwareRelease.self, from: data)
                guard let current = UpdateVersion(installed), let available = UpdateVersion(latest.tag_name), latest.downloadURL != nil else { throw URLError(.cannotParseResponse) }
                lastChecked = Date()
                UserDefaults.standard.set(lastChecked, forKey: "updates.lastChecked")
                release = available > current ? latest : nil
                status = release == nil ? "You're using the latest version." : "Portlane \(latest.tag_name.hasPrefix("v") ? String(latest.tag_name.dropFirst()) : latest.tag_name) is now available."
                notice = origin.showsNotice(available: release != nil, skipped: UserDefaults.standard.string(forKey: Self.skippedKey) == latest.tag_name)
                if origin.showsDetails { showDetails() }
            } catch {
                release = nil; notice = false
                status = "Unable to check for updates. Please try again later."
                if origin.showsDetails { showDetails() }
            }
        }
    }
    func showDetails() { notice = false; details = true }
    func later() { notice = false; details = false }
    func skip() { if let release { UserDefaults.standard.set(release.tag_name, forKey: Self.skippedKey) }; later() }
    func download() { if let url = release?.downloadURL { NSWorkspace.shared.open(url) } }
}

@MainActor struct UpdatesSettingsView: View {
    @ObservedObject private var updates = SoftwareUpdates.shared
    @AppStorage(SoftwareUpdates.automaticKey) private var automatic = true
    @State private var showingDetails = false
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("Software Update").font(.headline)
            VStack(alignment: .leading, spacing: 8) {
                Text("Current Version").font(.headline)
                Text("Portlane \(updates.installed)").foregroundStyle(.secondary)
                Text(updates.status).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 6) {
                Toggle("Automatically check for updates", isOn: $automatic).toggleStyle(PortlaneCheckboxStyle())
                Text("Check for new versions when Portlane launches.").font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                Button("Check for Updates") { updates.check(origin: .settings) }.disabled(updates.checking)
                if updates.release != nil && !updates.checking {
                    Button("View Update") { updates.notice = false; showingDetails = true }.portlanePrimaryAction()
                }
            }
        }.sheet(isPresented: $showingDetails) { UpdateDetailsView(close: { showingDetails = false }) }

    }
}

@MainActor struct UpdateDetailsView: View {
    var close: () -> Void = {}
    @ObservedObject private var updates = SoftwareUpdates.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(updates.release == nil ? "Software Update" : "Update Available")
                .font(.system(size: 18, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            if let release = updates.release {
                Text("Portlane \(release.tag_name.hasPrefix("v") ? String(release.tag_name.dropFirst()) : release.tag_name) is now available.")
                    .font(.system(size: 13))
                    .padding(.top, 12)
                Text("Current version: \(updates.installed)")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .padding(.top, 8)
                Spacer(minLength: 12)
                HStack(spacing: 8) {
                    if let url = release.releaseNotesURL {
                        Link(destination: url) { Text("Release Notes").underline().foregroundStyle(.primary) }
                            .font(.system(size: 13))
                            .buttonStyle(.plain)
                    }
                    Spacer(minLength: 8)
                    Button("Close") { updates.later(); close() }.keyboardShortcut(.cancelAction)
                    Button("Download") { updates.download(); updates.later(); close() }
                        .portlanePrimaryAction(height: 30, cornerRadius: 6)
                }
            } else {
                Text(updates.status).font(.system(size: 13)).padding(.top, 12)
                HStack {
                    Spacer()
                    Button("Done") { updates.later(); close() }
                        .portlanePrimaryAction(height: 30, cornerRadius: 6)
                        .keyboardShortcut(.cancelAction)
                }.padding(.top, 16)
            }
        }
        .padding(16)
        .frame(width: 440, height: updates.release == nil ? nil : 180)
        .buttonStyle(PortlaneButtonStyle(height: 30, cornerRadius: 6))
        .portlaneSheetSurface()
        .presentationCornerRadius(10)
    }
}

@MainActor struct UpdateNoticeView: View {
    let c: Chrome
    @ObservedObject private var updates = SoftwareUpdates.shared
    var body: some View {
        if updates.notice, let release = updates.release {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    PortlaneIcon(glyph: .download, color: .primary)
                    Text("Update Available").font(.headline)
                    Spacer(minLength: 0)
                    ToolButton(symbol: .close, title: "Dismiss Update", color: c.muted) { updates.later() }
                }
                Text("Portlane \(release.tag_name.hasPrefix("v") ? String(release.tag_name.dropFirst()) : release.tag_name) is now available.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    if let url = release.releaseNotesURL {
                        Link(destination: url) { Text("Release Notes").underline().foregroundStyle(.primary) }
                            .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                    Button("Download") { updates.download(); updates.later() }
                        .portlanePrimaryAction(height: 36, cornerRadius: 8)
                }
            }
            .padding(15)
            .frame(minHeight: 134)
            .modifier(PortlaneFloatingNoticeStyle(c: c, maximumWidth: 310, scrollbarWidth: 0, cornerRadius: 11))
        }
    }
}
