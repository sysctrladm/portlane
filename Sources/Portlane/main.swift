import Foundation
import Darwin

if ProcessInfo.processInfo.environment["PORTLANE_ASKPASS"] == "1" && CommandLine.arguments.count > 1 {
    // The executable starts on the main thread; AppKit prompts require the main actor.
    let status = MainActor.assumeIsolated { AskPass.run() }
    exit(status)
}
if CommandLine.arguments.dropFirst().first == "--portlane-self-test" {
    do { try AskPass.selfTest(); exit(0) }
    catch { FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8)); exit(1) }
}
// A closed SSH pipe must produce an I/O error, not terminate the application.
signal(SIGPIPE,SIG_IGN)
PortlaneApp.main()
