import Foundation
import Darwin
import PortlaneCore

if CommandLine.arguments.dropFirst().first == "--portlane-serial" {
    signal(SIGPIPE,SIG_IGN)
    guard CommandLine.arguments.count == 4 else { exit(2) }
    do {
        let status = try SerialProfile.runHelper(CommandLine.arguments[2],breakPath:CommandLine.arguments[3])
        if status != 0 { FileHandle.standardError.write(Data(("\r\nSerial connection ended: " + String(cString:strerror(status)) + "\r\n").utf8)) }
        exit(status == 0 ? 0 : min(125,status))
    } catch { FileHandle.standardError.write(Data("Serial configuration failed.\r\n".utf8));exit(2) }
}
if CommandLine.arguments.dropFirst().first == "--portlane-host-key" {
    let status = MainActor.assumeIsolated { HostKeyVerification.run(Array(CommandLine.arguments.dropFirst(2))) }
    exit(status)
}
if Array(CommandLine.arguments.dropFirst()) == ["--portlane-password-accepted","--local-command"] {exit(AskPass.authenticated())}
if ProcessInfo.processInfo.environment["PORTLANE_ASKPASS"] == "1" && CommandLine.arguments.count > 1 {
    // The executable starts on the main thread; AppKit prompts require the main actor.
    let status = MainActor.assumeIsolated { AskPass.run() }
    exit(status)
}
if CommandLine.arguments.dropFirst().first == "--portlane-self-test" {
    do { try AskPass.selfTest(); try HostKeyVerification.selfTest(); try MainActor.assumeIsolated { try InterfaceGlyphDrawing.selfTest(); try FileTableView.selectionSelfTest(); if CommandLine.arguments.count == 3 { try InterfaceGlyphDrawing.writeGallery(to: URL(fileURLWithPath: CommandLine.arguments[2])) } }; exit(0) }
    catch { FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8)); exit(1) }
}
// Only packaged GUI startup migrates preferences; helper and self-test
// invocations above must never modify the user's preferences.
if Bundle.main.bundleIdentifier == ApplicationIdentity.bundleIdentifier {
    ApplicationIdentity.migratePreferences()
}
// A closed SSH pipe must produce an I/O error, not terminate the application.
signal(SIGPIPE,SIG_IGN)
PortlaneApp.main()
