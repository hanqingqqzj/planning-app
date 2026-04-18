import Foundation

public struct PauseSegment: Codable, Equatable {
    public var start: Date
    public var end: Date

    public init(start: Date, end: Date) {
        self.start = start
        self.end = end
    }

    public func durationMinutes() -> Int {
        max(0, Int(end.timeIntervalSince(start) / 60))
    }
}

public struct ExecutionLog: Codable, Identifiable, Equatable {
    public var logId: UUID
    public var instanceId: UUID
    public var taskId: UUID?
    public var startedAt: Date
    public var endedAt: Date?
    public var pauseSegments: [PauseSegment]
    public var qualityScore: Int?
    public var reasonTags: [String]?
    public var currentPauseStartedAt: Date?

    public var id: UUID { logId }

    public init(
        logId: UUID = UUID(),
        instanceId: UUID,
        taskId: UUID? = nil,
        startedAt: Date,
        endedAt: Date? = nil,
        pauseSegments: [PauseSegment] = [],
        qualityScore: Int? = nil,
        reasonTags: [String]? = nil,
        currentPauseStartedAt: Date? = nil
    ) {
        self.logId = logId
        self.instanceId = instanceId
        self.taskId = taskId
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.pauseSegments = pauseSegments
        self.qualityScore = qualityScore
        self.reasonTags = reasonTags
        self.currentPauseStartedAt = currentPauseStartedAt
    }

    public func actualDurationMinutes() -> Int {
        let end = endedAt ?? startedAt
        var totalSeconds = max(0, end.timeIntervalSince(startedAt))

        for segment in pauseSegments {
            totalSeconds -= max(0, segment.end.timeIntervalSince(segment.start))
        }

        if let currentPauseStartedAt {
            totalSeconds -= max(0, end.timeIntervalSince(currentPauseStartedAt))
        }

        return max(0, Int(totalSeconds / 60))
    }
}
