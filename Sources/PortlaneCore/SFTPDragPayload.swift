import Foundation

public struct SFTPDragPayload: Codable, Equatable {
    public let session: UUID
    public let remote: Bool
    public let directory: String
    public let name: String
    public init(session: UUID, remote: Bool, directory: String, name: String) {
        self.session = session; self.remote = remote; self.directory = directory; self.name = name
    }
    public static func names(_ items: [Self], session: UUID, destinationRemote: Bool, sourceDirectory: String) -> [String]? {
        guard !items.isEmpty, items.allSatisfy({ $0.session == session && $0.remote != destinationRemote && $0.directory == sourceDirectory && (try? TransferDirectory.validate($0.name)) != nil }) else { return nil }
        let names = items.map(\.name)
        return Set(names).count == names.count ? names : nil
    }
}
