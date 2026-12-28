import Foundation

public enum SingleLineInput {
    public enum Policy { case reject, spaces, digits }
    public static func replacement(_ proposed: String, policy: Policy) -> String? {
        if policy == .digits {
            return proposed.utf8.allSatisfy { (48...57).contains($0) } ? proposed : nil
        }
        guard proposed.rangeOfCharacter(from: .newlines) != nil else { return proposed }
        guard policy == .spaces else { return nil }
        return proposed.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: .newlines).joined(separator: " ")
    }
}
