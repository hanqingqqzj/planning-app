import Foundation

public enum Weekday: Int, Codable, CaseIterable, Hashable {
    case monday = 1
    case tuesday = 2
    case wednesday = 3
    case thursday = 4
    case friday = 5
    case saturday = 6
    case sunday = 7
}

public enum Recurrence: Codable, Equatable {
    case none
    case daily
    case weekly(days: Set<Weekday>)

    private enum CodingKeys: String, CodingKey {
        case kind
        case days
    }

    private enum Kind: String, Codable {
        case none
        case daily
        case weekly
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(Kind.self, forKey: .kind)

        switch kind {
        case .none:
            self = .none
        case .daily:
            self = .daily
        case .weekly:
            let days = try container.decodeIfPresent(Set<Weekday>.self, forKey: .days) ?? []
            self = .weekly(days: days)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        switch self {
        case .none:
            try container.encode(Kind.none, forKey: .kind)
        case .daily:
            try container.encode(Kind.daily, forKey: .kind)
        case .weekly(let days):
            try container.encode(Kind.weekly, forKey: .kind)
            try container.encode(days, forKey: .days)
        }
    }
}

public struct Task: Codable, Identifiable, Equatable {
    public var id: UUID
    public var title: String
    public var categoryId: UUID?
    public var defaultEstimateMinutes: Int
    public var isMovable: Bool
    public var isSplittable: Bool
    public var prePromptMinutes: Int
    public var hardOverdueMinutes: Int
    public var recurrence: Recurrence

    public init(
        id: UUID = UUID(),
        title: String,
        categoryId: UUID? = nil,
        defaultEstimateMinutes: Int,
        isMovable: Bool = true,
        isSplittable: Bool = false,
        prePromptMinutes: Int = 10,
        hardOverdueMinutes: Int = 120,
        recurrence: Recurrence = .none
    ) {
        self.id = id
        self.title = title
        self.categoryId = categoryId
        self.defaultEstimateMinutes = max(0, defaultEstimateMinutes)
        self.isMovable = isMovable
        self.isSplittable = isSplittable
        self.prePromptMinutes = max(0, prePromptMinutes)
        self.hardOverdueMinutes = max(0, hardOverdueMinutes)
        self.recurrence = recurrence
    }
}
