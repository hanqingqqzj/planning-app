import Foundation

public struct NotificationRequestDTO: Codable, Equatable, Identifiable {
    public var id: String
    public var fireAt: Date
    public var title: String
    public var body: String
    public var category: String
    public var actionsKey: String

    public init(
        id: String,
        fireAt: Date,
        title: String,
        body: String,
        category: String,
        actionsKey: String
    ) {
        self.id = id
        self.fireAt = fireAt
        self.title = title
        self.body = body
        self.category = category
        self.actionsKey = actionsKey
    }
}

public struct NotificationPlannerSettings: Equatable {
    public var includeHardOverdueReminder: Bool
    public var category: String
    public var actionsKey: String
    public var defaultTitle: String

    public init(
        includeHardOverdueReminder: Bool = true,
        category: String = "PLANNER_ACTIONS",
        actionsKey: String = "start,snooze10,snooze30,openApp",
        defaultTitle: String = "Planner Reminder"
    ) {
        self.includeHardOverdueReminder = includeHardOverdueReminder
        self.category = category
        self.actionsKey = actionsKey
        self.defaultTitle = defaultTitle
    }
}
