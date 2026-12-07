import Foundation
import CPortlaneSerial

public struct SerialProfile: Codable, Equatable {
    public var device: String = ""
    public var baud: Int = 9600
    public var bits: Int = 8
    public var parity: Int = 0
    public var stops: Int = 1
    public var flow: Int = 0
    public var echo: Bool = false
    public var ending: Int = 0
    public var encoding: Int? = nil // nil/0 UTF-8, 1 ASCII
    public var dtr: Int? = nil // nil/0 unchanged, 1 asserted, 2 cleared
    public var rts: Int? = nil
    public init() {}
    public static let rates = [300,600,1200,2400,4800,9600,19200,38400,57600,115200,230400,460800,921600]
    public func validate() throws {
        guard device.hasPrefix("/dev/cu."), !device.dropFirst(5).contains("/"), device.count > 8,
            !device.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }),
            (300...921600).contains(baud), (5...8).contains(bits), (0...2).contains(parity),
            (1...2).contains(stops), (0...2).contains(flow), (0...2).contains(ending),
            (0...1).contains(encoding ?? 0), (0...2).contains(dtr ?? 0), (0...2).contains(rts ?? 0), flow != 1 || (rts ?? 0) == 0 else {
            throw HostError.invalid("Choose a valid serial device and configuration.")
        }
    }
    public func arguments(breakPath: String) throws -> [String] {
        try validate()
        let data = try JSONEncoder().encode(self)
        return ["--portlane-serial", data.base64EncodedString(), breakPath]
    }
    public func testPort() throws {
        try validate()
        let result = pl_serial_run(device, Int32(baud), Int32(bits), Int32(parity), Int32(stops), Int32(flow), echo ? 1 : 0, Int32(ending), Int32(encoding ?? 0), Int32(dtr ?? 0), Int32(rts ?? 0), 1, "")
        if result != 0 { throw NSError(domain: NSPOSIXErrorDomain, code: Int(result)) }
    }
    public static func runHelper(_ encoded: String, breakPath: String) throws -> Int32 {
        guard let data = Data(base64Encoded: encoded) else { throw HostError.invalid("Invalid serial configuration.") }
        let p = try JSONDecoder().decode(Self.self, from:data); try p.validate()
        guard breakPath.range(of: "^/tmp/portlane-serial[.][A-Za-z0-9]+/break$",options:.regularExpression) != nil else { throw HostError.invalid("Invalid serial control directory.") }
        return pl_serial_run(p.device, Int32(p.baud), Int32(p.bits), Int32(p.parity), Int32(p.stops), Int32(p.flow), p.echo ? 1 : 0, Int32(p.ending), Int32(p.encoding ?? 0), Int32(p.dtr ?? 0), Int32(p.rts ?? 0), 0, breakPath)
    }
}
