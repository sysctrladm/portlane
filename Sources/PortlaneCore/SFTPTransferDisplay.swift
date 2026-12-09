import Foundation

/// Presentation only. The transfer and notice lifecycles do not depend on this preference.
public enum SFTPTransferDisplay: String, CaseIterable {
    case bottomBar, floatingCard

    public static let storageKey = "sftpTransferDisplay"
    public static let defaultMode: Self = .floatingCard
    public static let progressHeight: Double = 58

    public init(stored: String?) {
        self = stored.flatMap(Self.init(rawValue:)) ?? Self.defaultMode
    }

    public var title: String {
        switch self {
        case .bottomBar: return "Bottom Bar"
        case .floatingCard: return "Floating Card"
        }
    }

    public var explanation: String {
        switch self {
        case .bottomBar: return "Display transfer progress and notifications in a temporary area below the file lists."
        case .floatingCard: return "Display transfer progress and notifications in a floating card above the file browser footer."
        }
    }

    /// Reserve space inside both lists, not below the file-count footers.
    public func reservedHeight(transferring: Bool, hasNotice: Bool) -> Double {
        guard self == .bottomBar else { return 0 }
        if transferring { return Self.progressHeight }
        return hasNotice ? ScriptsPanelLayout.headerHeight : 0
    }
}
