import Foundation

public final class ExecutionService {
    public init() {}

    public func start(instanceId: UUID, at: Date) -> ExecutionLog {
        ExecutionLog(
            instanceId: instanceId,
            startedAt: at,
            endedAt: nil,
            pauseSegments: [],
            qualityScore: nil,
            reasonTags: nil,
            currentPauseStartedAt: nil
        )
    }

    public func pause(_ log: ExecutionLog, at: Date) -> ExecutionLog {
        guard log.endedAt == nil else { return log }
        guard log.currentPauseStartedAt == nil else { return log }

        var updated = log
        updated.currentPauseStartedAt = max(at, log.startedAt)
        return updated
    }

    public func resume(_ log: ExecutionLog, at: Date) -> ExecutionLog {
        guard let pauseStart = log.currentPauseStartedAt else { return log }

        var updated = log
        let pauseEnd = max(at, pauseStart)
        updated.pauseSegments.append(PauseSegment(start: pauseStart, end: pauseEnd))
        updated.currentPauseStartedAt = nil
        return updated
    }

    public func finish(_ log: ExecutionLog, at: Date, qualityScore: Int?) -> ExecutionLog {
        var updated = log
        let finalEnd = max(at, log.startedAt)

        if let pauseStart = updated.currentPauseStartedAt {
            updated.pauseSegments.append(PauseSegment(start: pauseStart, end: max(finalEnd, pauseStart)))
            updated.currentPauseStartedAt = nil
        }

        updated.endedAt = finalEnd
        updated.qualityScore = qualityScore
        return updated
    }
}
