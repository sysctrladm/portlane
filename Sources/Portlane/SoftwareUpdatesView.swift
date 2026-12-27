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
    private var manualRequested = false
    private var detailsRequested = false
    var installed: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unknown" }
    var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "Unknown" }
    func startup() {
        guard !launched else { return }
        launched = true
        if UserDefaults.standard.object(forKey: Self.automaticKey) as? Bool ?? true { check(manual: false) }
    }
    func check(manual: Bool = true, showDetails: Bool = true) {
        manualRequested = manualRequested || manual
        detailsRequested = detailsRequested || (manual && showDetails)
        guard !checking else { return }
        checking = true
        status = "Checking for updates…"
        Task {
            defer { checking = false; manualRequested = false; detailsRequested = false }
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
                status = release == nil ? "You're up to date." : "Portlane \(latest.tag_name) is available."
                notice = release != nil && (manualRequested || UserDefaults.standard.string(forKey: Self.skippedKey) != latest.tag_name)
                if detailsRequested { details = true }
            } catch {
                release = nil; notice = false
                status = "Unable to check for updates. Please try again later."
                if detailsRequested { details = true }
            }
        }
    }
    func later() { notice = false; details = false }
    func skip() { if let release { UserDefaults.standard.set(release.tag_name, forKey: Self.skippedKey) }; later() }
    func download() { if let url = release?.downloadURL { NSWorkspace.shared.open(url) } }
}

@MainActor struct UpdatesSettingsView: View {
    @ObservedObject private var updates = SoftwareUpdates.shared
    @AppStorage(SoftwareUpdates.automaticKey) private var automatic = true
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("Software Update").font(.headline)
            Toggle("Automatically check for updates", isOn: $automatic).toggleStyle(PortlaneCheckboxStyle())
            Text("Check for new versions when Portlane launches.").font(.caption).foregroundStyle(.secondary)
            PortlaneSurfaceDivider()
            HStack {
                VStack(alignment: .leading) {
                    Text("Installed version: \(updates.installed)")
                    Text("Last checked")
                    Text(updates.lastChecked?.formatted(date: .abbreviated, time: .shortened) ?? "Not yet checked").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Check for Updates") { updates.check(showDetails: false) }.disabled(updates.checking)
            }
            Text(updates.status).foregroundStyle(.secondary)
            if let release = updates.release {
                if let url = release.changelogURL(installed: updates.installed) { Link("View Changelog", destination: url) }
                HStack { Button("Skip Version") { updates.skip() }; Button("Download Update") { updates.download() }.portlanePrimaryAction() }
            }
        }

    }
}

@MainActor struct UpdateDetailsView: View {
    @ObservedObject private var updates = SoftwareUpdates.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("Software Update").font(.title2.weight(.semibold))
            Text(updates.status)
            if let release = updates.release {
                HStack(alignment: .top, spacing: 32) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Installed version").font(.caption).foregroundStyle(.secondary)
                        Text(updates.installed).font(.headline)
                        Text("Build \(updates.build)").font(.caption).foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Available version").font(.caption).foregroundStyle(.secondary)
                        Text(release.tag_name).font(.headline)
                    }
                    Spacer()
                }
                PortlaneSurfaceDivider()
                Text("What's New").font(.headline)
                if let url = release.changelogURL(installed: updates.installed) { Link("View Changelog", destination: url) }
            }
            PortlaneSurfaceDivider()
            HStack {
                Spacer()
                if updates.release != nil {
                    Button("Skip Version") { updates.skip() }
                    Button("Later") { updates.later() }
                    Button("Download Update") { updates.download(); updates.later() }.portlanePrimaryAction()
                } else { Button("Done") { updates.later() }.portlanePrimaryAction() }
            }
        }.padding(PortlanePopupDesign.padding).frame(width: 480)
            .buttonStyle(PortlaneButtonStyle(height: 34)).portlaneWindowSurface()
    }
}

@MainActor struct UpdateNoticeView: View {
    let c: Chrome
    @ObservedObject private var updates = SoftwareUpdates.shared
    var body: some View {
        if updates.notice, let release = updates.release {
            VStack(alignment: .leading, spacing: 8) {
                HStack { PortlaneIcon(glyph: .info, color: .primary); Text("New Version Available").font(.headline) }
                Text("Portlane \(release.tag_name) is available.").font(.caption)
                HStack {
                    Spacer()
                    Button("Later") { updates.later() }
                    Button("View Update") { updates.details = true }.portlanePrimaryAction()
                }
            }.padding(12)
                .buttonStyle(PortlaneButtonStyle(height: 30))
                .modifier(PortlaneFloatingNoticeStyle(c: c, maximumWidth: 280, scrollbarWidth: 0))
        }
    }
}
