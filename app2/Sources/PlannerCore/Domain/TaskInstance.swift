import Foundation

public enum TaskInstanceStatus: String, Codable, Equatable, Sendable {
    case planned
    case inProgress
    case done
    case skipped
    case needsConfirm
}

public struct TaskInstance: Codable, Identifiable, Equatable, Sendable {
    public var instanceId: UUID
    public var taskId: UUID
    public var plannedStart: Date
    public var plannedEnd: Date
    public var status: TaskInstanceStatus
    public var prePromptMinutes: Int
    public var hardOverdueMinutes: Int

    public var id: UUID { instanceId }

    public init(
        instanceId: UUID = UUID(),
        taskId: UUID,
        plannedStart: Date,
        plannedEnd: Date,
        status: TaskInstanceStatus = .planned,
        prePromptMinutes: Int = 10,
        hardOverdueMinutes: Int = 120
    ) {
        self.instanceId = instanceId
        self.taskId = taskId
        self.plannedStart = plannedStart
        self.plannedEnd = plannedEnd
        self.status = status
        self.prePromptMinutes = max(0, prePromptMinutes)
        self.hardOverdueMinutes = max(0, hardOverdueMinutes)
    }

    public func plannedDurationMinutes() -> Int {
        max(0, Int(plannedEnd.timeIntervalSince(plannedStart) / 60))
    }
}
