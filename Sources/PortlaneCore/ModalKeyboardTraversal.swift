/// Focus order for application-owned native dialogs, independent of AppKit's
/// system-wide keyboard navigation preference. The UI verifies actual focus.
public enum ModalKeyboardTraversal {
    public static func candidates(current: Int?, eligible: [Bool], backwards: Bool) -> [Int] {
        guard !eligible.isEmpty else { return [] }
        let count = eligible.count
        let start = current.flatMap { eligible.indices.contains($0) ? $0 : nil }
        let order: [Int]
        if let start {
            order = (1...count).map { step in
                (start + count + (backwards ? -step : step)) % count
            }
        } else {
            order = backwards ? Array(eligible.indices.reversed()) : Array(eligible.indices)
        }
        return order.filter { eligible[$0] }
    }
}
