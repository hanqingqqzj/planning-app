import Foundation

public enum ScheduleConflictKind: String, Codable, Equatable {
    case instanceOverlap
    case busyBlockOverlap
    case unscheduled
}

public struct ScheduleConflict: Codable, Equatable, Identifiable {
    public var id: UUID
    public var kind: ScheduleConflictKind
    public var instanceId: UUID
    public var otherInstanceId: UUID?
    public var busyBlockId: UUID?
    public var message: String

    public init(
        id: UUID = UUID(),
        kind: ScheduleConflictKind,
        instanceId: UUID,
        otherInstanceId: UUID? = nil,
        busyBlockId: UUID? = nil,
        message: String
    ) {
        self.id = id
        self.kind = kind
        self.instanceId = instanceId
        self.otherInstanceId = otherInstanceId
        self.busyBlockId = busyBlockId
        self.message = message
    }
}

public struct ScheduleResult: Equatable {
    public var instances: [TaskInstance]
    public var conflicts: [ScheduleConflict]
    public var explanations: [String]

    public init(
        instances: [TaskInstance],
        conflicts: [ScheduleConflict] = [],
        explanations: [String] = []
    ) {
        self.instances = instances
        self.conflicts = conflicts
        self.explanations = explanations
    }
}
