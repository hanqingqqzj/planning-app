import Foundation

public enum BusyBlockSource: String, Codable, Equatable {
    case locked
    case imported
    case calendar
    case system
}

public struct BusyBlock: Codable, Identifiable, Equatable {
    public var id: UUID
    public var start: Date
    public var end: Date
    public var isHardConstraint: Bool
    public var source: BusyBlockSource

    public init(
        id: UUID = UUID(),
        start: Date,
        end: Date,
        isHardConstraint: Bool,
        source: BusyBlockSource
    ) {
        self.id = id
        self.start = start
        self.end = end
        self.isHardConstraint = isHardConstraint
        self.source = source
    }
}
