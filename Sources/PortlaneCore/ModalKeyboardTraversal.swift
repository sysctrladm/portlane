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

/// Tracks one deliberate Return/Enter press for the opted-in native dialog.
/// Repeats, mismatched key releases or cancelled presses cannot confirm.
public struct ModalReturnActivation {
    public enum Action: Equatable { case confirm, cancel }
    private var pending: (key: UInt16, confirmationFocused: Bool)?

    public init() {}

    public mutating func press(key: UInt16, repeated: Bool, confirmationFocused: Bool) {
        guard !repeated else { return }
        pending = (key, confirmationFocused)
    }

    public mutating func release(key: UInt16, eligible: Bool, confirmationFocused: Bool) -> Action? {
        defer { pending = nil }
        guard let pending, pending.key == key, eligible,
              pending.confirmationFocused == confirmationFocused else { return nil }
        return confirmationFocused ? .confirm : .cancel
    }

    public mutating func cancel() { pending = nil }
}
