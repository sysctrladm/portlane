import XCTest
@testable import PortlaneCore

final class RemoteStatisticsTests: XCTestCase {
    func testCPUUsesDeltasAndDoesNotDoubleCountGuest() {
        let output = """
        login banner
        PLCPU1 cpu 100 0 100 1000 50 0 0 0 90 0
        PLCPU2 cpu 120 0 110 1060 60 0 0 0 110 0
        PLTOTAL 1000
        PLAVAIL 910
        PLDISK 9%
        """
        XCTAssertEqual(RemoteStatistics.parse(output), .init(cpu:30,memory:9,disk:9))
    }
    func testUnavailableAndMalformedAreNotZero() {
        XCTAssertEqual(RemoteStatistics.parse("PLCPU1 cpu 10 0 0 20\nPLCPU2 cpu 9 0 0 20\nPLTOTAL 0\nPLAVAIL 0\nPLDISK 101%"), .init())
        XCTAssertEqual(RemoteStatistics.parse("PLTOTAL 100\nPLAVAIL 150\nPLDISK 0%"), .init(disk:0))
        XCTAssertEqual(RemoteStatistics.parse("PLDISK 7%\nPLDISK 8%"), .init())
        XCTAssertEqual(RemoteStatistics.parse(String(repeating:"x",count:4097)), .init())
        XCTAssertEqual(RemoteStatistics.parse("PLCPU1 cpu 1 1 1 1\nPLCPU2 cpu 1 1 1 1\nPLTOTAL 100\nPLAVAIL 100"), .init(memory:0))
    }
    func testReadOnlyCommandProducesParseableMetricsOnLocalShell() throws {
        let process=Process(), pipe=Pipe()
        process.executableURL=URL(fileURLWithPath:"/bin/sh")
        process.arguments=["-c",RemoteStatistics.command]
        process.standardOutput=pipe;process.standardError=FileHandle.nullDevice
        try process.run()
        let data=pipe.fileHandleForReading.readDataToEndOfFile();process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus,0)
        let result=RemoteStatistics.parse(String(decoding:data,as:UTF8.self))
        XCTAssertNotNil(result.disk)
        #if os(Linux)
        XCTAssertNotNil(result.cpu);XCTAssertNotNil(result.memory)
        #endif
    }
    func testPrivateSocketAndFailClosedClientArguments() throws {
        let a=try XCTUnwrap(RemoteMonitorSocket()), b=try XCTUnwrap(RemoteMonitorSocket())
        defer { a.close(); b.close() }
        XCTAssertNotEqual(a.path,b.path)
        let directory=(a.path as NSString).deletingLastPathComponent
        let mode=try FileManager.default.attributesOfItem(atPath:directory)[.posixPermissions] as? NSNumber
        XCTAssertEqual(mode?.intValue,0o700)
        let base=["-o","ControlMaster=no","-o","ControlPath=none","--","example.org"]
        let master=a.masterArguments(base)
        XCTAssertEqual(Array(master.prefix(8)),["-o","ControlMaster=yes","-o","ControlPath="+a.path,"-o","ControlPersist=no","-o","ForkAfterAuthentication=no"])
        XCTAssertEqual(Array(master.suffix(base.count)),base)
        for option in ["BatchMode=yes","ProxyCommand=/usr/bin/false","ClearAllForwardings=yes","ForwardAgent=no","ForwardX11=no","PermitLocalCommand=no","StrictHostKeyChecking=yes"] {XCTAssertTrue(a.sampleArguments.contains(option))}
        XCTAssertEqual(Array(a.sampleArguments.suffix(3)),["--","portlane-monitor.invalid",RemoteStatistics.command])
        a.close();XCTAssertFalse(FileManager.default.fileExists(atPath:directory))
    }
    func testMissingSocketDoesNotStartConnection() async throws {
        let socket=try XCTUnwrap(RemoteMonitorSocket());socket.close()
        let result=await socket.sample()
        XCTAssertEqual(result,.init())
    }
}
