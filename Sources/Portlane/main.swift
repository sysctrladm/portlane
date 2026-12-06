import Foundation
import Darwin

if ProcessInfo.processInfo.environment["PORTLANE_ASKPASS"] == "1" && CommandLine.arguments.count > 1 {
    exit(AskPass.run())
}
if CommandLine.arguments.dropFirst().first == "--portlane-self-test" {
    do { try AskPass.selfTest(); exit(0) }
    catch { FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8)); exit(1) }
}
PortlaneApp.main()
