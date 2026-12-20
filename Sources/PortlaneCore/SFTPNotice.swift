import Foundation

public enum SFTPNoticeKind: Equatable {
    case uploaded, downloaded, cancelled, renamed, createdFolder, deleted
    public var title: String {
        switch self {
        case .uploaded: return "Upload completed."
        case .downloaded: return "Download completed."
        case .cancelled: return "Transfer cancelled. Completed files may remain."
        case .renamed: return "Item renamed."
        case .createdFolder: return "Folder created."
        case .deleted: return "Selected items deleted."
        }
    }
    public var duration: TimeInterval { self == .cancelled ? 8 : 5 }
}

/// Monotonic countdown; pausing never resets the original lifetime.
public struct SFTPTransientNotice: Equatable, Identifiable {
    public let id = UUID()
    public let kind: SFTPNoticeKind
    public let detail: String?
    private var budget: TimeInterval
    private var resumedAt: TimeInterval?
    public init(kind: SFTPNoticeKind, detail: String? = nil, now: TimeInterval) {
        self.kind = kind; self.detail = detail; budget = kind.duration; resumedAt = now
    }
    public var paused: Bool { resumedAt == nil }
    public func remaining(at now: TimeInterval) -> TimeInterval {
        max(0, budget - (resumedAt.map { max(0, now - $0) } ?? 0))
    }
    public func remainingFraction(at now: TimeInterval) -> Double {
        min(1, max(0, remaining(at: now) / kind.duration))
    }
    public func remainingSeconds(at now: TimeInterval) -> Int {
        Int(remaining(at: now).rounded(.up))
    }
    public mutating func setPaused(_ value: Bool, now: TimeInterval) {
        guard value != paused else { return }
        if value { budget = remaining(at: now); resumedAt = nil }
        else { resumedAt = now }
    }
}
