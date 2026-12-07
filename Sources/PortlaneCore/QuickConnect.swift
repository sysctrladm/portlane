import Foundation

public enum QuickConnect {
    public static func parse(_ text: String) throws -> Host {
        var parts = text.split(whereSeparator: \.isWhitespace).map(String.init)
        if parts.first == "ssh" { parts.removeFirst() }
        var port = 22; var endpoint: String?; var seenPort = false
        while !parts.isEmpty {
            let item = parts.removeFirst()
            if item == "-p" {
                guard !seenPort, !parts.isEmpty, let number = Int(parts.removeFirst()) else { throw HostError.invalid("Enter one valid SSH port.") }
                port = number; seenPort = true
            } else {
                guard endpoint == nil, !item.hasPrefix("-") else { throw HostError.invalid("Use ssh user@host [-p port]. Shell commands and other flags are not accepted.") }
                endpoint = item
            }
        }
        guard let endpoint else { throw HostError.invalid("Enter a hostname or username@hostname.") }
        let fields = endpoint.split(separator:"@", omittingEmptySubsequences:false)
        guard fields.count <= 2, fields.allSatisfy({ !$0.isEmpty }) else { throw HostError.invalid("Invalid SSH destination.") }
        var address = String(fields.last!)
        if address.hasPrefix("["), address.hasSuffix("]") { address = String(address.dropFirst().dropLast()) }
        let host = Host(name:endpoint,address:address,port:port,username:fields.count == 2 ? String(fields[0]) : "",authentication:.automatic)
        try host.validate(); return host
    }
}
