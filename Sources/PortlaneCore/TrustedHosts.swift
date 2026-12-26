import Foundation

/// Line-preserving editing of ordinary known_hosts entries. OpenSSH supplies
/// matching line numbers (including hashed hostnames); wildcard, negated and
/// marked entries are never rewritten by the application.
public enum TrustedHosts {
    public struct Entry: Identifiable, Equatable {
        public let line: Int
        public let hosts: String
        public let type: String
        public let key: String
        public let marker: String?
        public var id: Int { line }
        public var editable: Bool { marker == nil && !hosts.contains("*") && !hosts.contains("?") && !hosts.contains("!") }
    }
    public static func entries(_ text: String) -> [Entry] {
        text.components(separatedBy: "\n").enumerated().compactMap { index, line in
            let fields = line.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\r" }).map(String.init)
            guard let first = fields.first, !first.hasPrefix("#") else { return nil }
            let marker = first.hasPrefix("@") ? first : nil
            let offset = marker == nil ? 0 : 1
            guard fields.count >= offset + 3 else { return nil }
            return Entry(line: index + 1, hosts: fields[offset], type: fields[offset+1], key: fields[offset+2], marker: marker)
        }
    }
    public static func validEndpoint(_ value: String) -> Bool {
        value.utf8.count <= 1024 && value.range(of: #"\A(?:[A-Za-z0-9_.:%-]+|\[[A-Za-z0-9_.:%-]+\]:[0-9]{1,5})\z"#, options: .regularExpression) != nil && !value.hasPrefix("-")
    }
    public static func validKey(type: String, key: String) -> Bool {
        guard type.utf8.count < 128, type.range(of: #"\A[A-Za-z0-9@._+-]+\z"#,options:.regularExpression) != nil, !type.contains("-cert-"), key.utf8.count < 65536, let bytes = Data(base64Encoded: key), bytes.count > 4 else { return false }
        let length = bytes.prefix(4).reduce(0) { ($0 << 8) | Int($1) }
        return length > 0 && length <= bytes.count-4 && String(data: bytes.dropFirst(4).prefix(length),encoding:.utf8) == type
    }
    public static func matchingLines(_ output: String) -> Set<Int> {
        Set(output.components(separatedBy:"\n").compactMap { line in
            guard line.hasPrefix("# Host "), let range = line.range(of: " found: line ") else { return nil }
            return Int(line[range.upperBound...].prefix(while: { $0.isASCII && $0.isNumber }))
        })
    }
    public static func replacing(_ text: String, endpoint: String, matches: Set<Int>, type: String, key: String, storedName: String? = nil, retireAllAlgorithms: Bool = false) throws -> String {
        let name = storedName ?? endpoint
        guard name == endpoint || name.range(of: #"\A\|1\|[A-Za-z0-9+/=]+\|[A-Za-z0-9+/=]+\z"#,options:.regularExpression) != nil else { throw HostError.invalid("Invalid stored host name.") }
        guard validEndpoint(endpoint), validKey(type:type,key:key) else { throw HostError.invalid("Invalid server key.") }
        var lines = text.components(separatedBy:"\n")
        for entry in entries(text).filter({ matches.contains($0.line) && (retireAllAlgorithms || $0.type == type) }).reversed() {
            guard entry.editable else { throw HostError.invalid("Protected trust entry. Use OpenSSH administration tools.") }
            if entry.hosts.hasPrefix("|1|") && !entry.hosts.contains(",") { lines.remove(at:entry.line-1); continue }
            let names = entry.hosts.components(separatedBy:",")
            let remaining = names.filter { $0.caseInsensitiveCompare(endpoint) != .orderedSame }
            guard remaining.count < names.count else { throw HostError.invalid("Cannot safely edit the matching host entry.") }
            if remaining.isEmpty { lines.remove(at:entry.line-1) }
            else {
                let line = lines[entry.line-1]
                guard let range = line.range(of:entry.hosts) else { throw HostError.invalid("Cannot locate host entry.") }
                lines[entry.line-1].replaceSubrange(range,with:remaining.joined(separator:","))
            }
        }
        var result = lines.joined(separator:"\n")
        if !result.isEmpty && !result.hasSuffix("\n") { result += "\n" }
        return result + "\(name) \(type) \(key)\n"
    }
    public static func removingAllEditable(_ text:String) -> String {
        let editable=Set(entries(text).filter(\.editable).map(\.line))
        return text.components(separatedBy:"\n").enumerated().filter{!editable.contains($0.offset+1)}.map(\.element).joined(separator:"\n")
    }
    public static func removing(_ text:String, entry:Entry) throws -> String {
        guard entry.editable, entries(text).contains(entry) else { throw HostError.invalid("Trust entry changed or is protected. Refresh first.") }
        var lines = text.components(separatedBy:"\n"); lines.remove(at:entry.line-1); return lines.joined(separator:"\n")
    }
    /// SwiftTerm 1.10.1 delivers waitpid status, not Foundation terminationStatus.
    public static func exitStatus(_ status:Int32?) -> Int32? {
        guard let status, status >= 0 else { return nil }
        let signal = status & 0x7f
        if signal == 0 { return (status >> 8) & 0xff }
        if signal == 0x7f { return nil }
        return 128 + signal
    }
}
