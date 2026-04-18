#if canImport(Foundation)
import Foundation
import PlannerCore

enum TaskRepeatFrequency: String, Codable, Equatable, CaseIterable {
    case weekly
    case monthly
}

struct TaskRepeatCustomRule: Codable, Equatable {
    var frequency: TaskRepeatFrequency
    var interval: Int
    var weekdays: Set<Weekday>

    init(
        frequency: TaskRepeatFrequency = .weekly,
        interval: Int = 1,
        weekdays: Set<Weekday> = [.monday]
    ) {
        self.frequency = frequency
        self.interval = max(1, interval)
        self.weekdays = weekdays.isEmpty ? [.monday] : weekdays
    }
}

enum TaskRepeatRule: Codable, Equatable {
    case never
    case everyDay
    case everyWeek
    case every2Weeks
    case everyMonth
    case everyYear
    case custom(TaskRepeatCustomRule)

    private enum CodingKeys: String, CodingKey {
        case kind
        case custom
    }

    private enum Kind: String, Codable {
        case never
        case everyDay
        case everyWeek
        case every2Weeks
        case everyMonth
        case everyYear
        case custom
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(Kind.self, forKey: .kind)

        switch kind {
        case .never:
            self = .never
        case .everyDay:
            self = .everyDay
        case .everyWeek:
            self = .everyWeek
        case .every2Weeks:
            self = .every2Weeks
        case .everyMonth:
            self = .everyMonth
        case .everyYear:
            self = .everyYear
        case .custom:
            let rule = try container.decodeIfPresent(TaskRepeatCustomRule.self, forKey: .custom) ?? TaskRepeatCustomRule()
            self = .custom(rule)
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .never:
            try container.encode(Kind.never, forKey: .kind)
        case .everyDay:
            try container.encode(Kind.everyDay, forKey: .kind)
        case .everyWeek:
            try container.encode(Kind.everyWeek, forKey: .kind)
        case .every2Weeks:
            try container.encode(Kind.every2Weeks, forKey: .kind)
        case .everyMonth:
            try container.encode(Kind.everyMonth, forKey: .kind)
        case .everyYear:
            try container.encode(Kind.everyYear, forKey: .kind)
        case .custom(let rule):
            try container.encode(Kind.custom, forKey: .kind)
            try container.encode(rule, forKey: .custom)
        }
    }
}

struct TaskRepeatSettingRecord: Codable, Equatable {
    var taskId: UUID
    var rule: TaskRepeatRule
    var updatedAt: Date

    init(taskId: UUID, rule: TaskRepeatRule, updatedAt: Date = Date()) {
        self.taskId = taskId
        self.rule = rule
        self.updatedAt = updatedAt
    }
}

struct SmartTaskList: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var note: String
    var colorHex: String
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        note: String = "",
        colorHex: String = "#4F46E5",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.note = note
        self.colorHex = colorHex
        self.createdAt = createdAt
    }
}

struct TaskHistoryRecord: Codable, Identifiable, Equatable {
    var id: UUID
    var title: String
    var defaultDurationMinutes: Int
    var prePromptMinutes: Int
    var isMovable: Bool
    var note: String
    var listId: UUID?
    var createdAt: Date
    var startedAt: Date?
    var endedAt: Date?
    var lastUsedAt: Date?
    var isPinned: Bool
    var usageCount: Int

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case defaultDurationMinutes
        case prePromptMinutes
        case isMovable
        case note
        case listId
        case createdAt
        case startedAt
        case endedAt
        case lastUsedAt
        case isPinned
        case usageCount
    }

    init(
        id: UUID = UUID(),
        title: String,
        defaultDurationMinutes: Int,
        prePromptMinutes: Int,
        isMovable: Bool,
        note: String = "",
        listId: UUID? = nil,
        createdAt: Date = Date(),
        startedAt: Date? = nil,
        endedAt: Date? = nil,
        lastUsedAt: Date? = nil,
        isPinned: Bool = false,
        usageCount: Int = 0
    ) {
        self.id = id
        self.title = title
        self.defaultDurationMinutes = max(1, defaultDurationMinutes)
        self.prePromptMinutes = max(0, prePromptMinutes)
        self.isMovable = isMovable
        self.note = note
        self.listId = listId
        self.createdAt = createdAt
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.lastUsedAt = lastUsedAt
        self.isPinned = isPinned
        self.usageCount = max(0, usageCount)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        defaultDurationMinutes = max(1, try container.decode(Int.self, forKey: .defaultDurationMinutes))
        prePromptMinutes = max(0, try container.decode(Int.self, forKey: .prePromptMinutes))
        isMovable = try container.decode(Bool.self, forKey: .isMovable)
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
        listId = try container.decodeIfPresent(UUID.self, forKey: .listId)
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        startedAt = try container.decodeIfPresent(Date.self, forKey: .startedAt)
        endedAt = try container.decodeIfPresent(Date.self, forKey: .endedAt)
        lastUsedAt = try container.decodeIfPresent(Date.self, forKey: .lastUsedAt)
        isPinned = try container.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        usageCount = max(0, try container.decodeIfPresent(Int.self, forKey: .usageCount) ?? 0)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(defaultDurationMinutes, forKey: .defaultDurationMinutes)
        try container.encode(prePromptMinutes, forKey: .prePromptMinutes)
        try container.encode(isMovable, forKey: .isMovable)
        try container.encode(note, forKey: .note)
        try container.encodeIfPresent(listId, forKey: .listId)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encodeIfPresent(startedAt, forKey: .startedAt)
        try container.encodeIfPresent(endedAt, forKey: .endedAt)
        try container.encodeIfPresent(lastUsedAt, forKey: .lastUsedAt)
        try container.encode(isPinned, forKey: .isPinned)
        try container.encode(usageCount, forKey: .usageCount)
    }

    var referenceDate: Date {
        [endedAt, startedAt, lastUsedAt, createdAt]
            .compactMap { $0 }
            .max() ?? createdAt
    }
}

struct TaskHistoryLink: Codable, Equatable {
    var taskId: UUID
    var historyId: UUID
}

struct CalendarEventLink: Codable, Equatable {
    var instanceId: UUID
    var eventIdentifier: String
}

struct PlannerAppStateSnapshot: Codable, Equatable {
    var smartLists: [SmartTaskList]
    var history: [TaskHistoryRecord]
    var links: [TaskHistoryLink]
    var calendarLinks: [CalendarEventLink]
    var repeatSettings: [TaskRepeatSettingRecord]

    private enum CodingKeys: String, CodingKey {
        case smartLists
        case history
        case links
        case calendarLinks
        case repeatSettings
    }

    init(
        smartLists: [SmartTaskList] = [],
        history: [TaskHistoryRecord] = [],
        links: [TaskHistoryLink] = [],
        calendarLinks: [CalendarEventLink] = [],
        repeatSettings: [TaskRepeatSettingRecord] = []
    ) {
        self.smartLists = smartLists
        self.history = history
        self.links = links
        self.calendarLinks = calendarLinks
        self.repeatSettings = repeatSettings
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        smartLists = try container.decodeIfPresent([SmartTaskList].self, forKey: .smartLists) ?? []
        history = try container.decodeIfPresent([TaskHistoryRecord].self, forKey: .history) ?? []
        links = try container.decodeIfPresent([TaskHistoryLink].self, forKey: .links) ?? []
        calendarLinks = try container.decodeIfPresent([CalendarEventLink].self, forKey: .calendarLinks) ?? []
        repeatSettings = try container.decodeIfPresent([TaskRepeatSettingRecord].self, forKey: .repeatSettings) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(smartLists, forKey: .smartLists)
        try container.encode(history, forKey: .history)
        try container.encode(links, forKey: .links)
        try container.encode(calendarLinks, forKey: .calendarLinks)
        try container.encode(repeatSettings, forKey: .repeatSettings)
    }
}
#endif
