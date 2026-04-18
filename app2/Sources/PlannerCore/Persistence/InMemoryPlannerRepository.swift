import Foundation

public final class InMemoryPlannerRepository: PlannerRepository {
    private let lock = NSLock()
    private var tasksByID: [UUID: Task] = [:]
    private var instancesByID: [UUID: TaskInstance] = [:]
    private var logsByID: [UUID: ExecutionLog] = [:]

    public init() {}

    public func upsertTask(_ task: Task) throws {
        lock.withLock {
            tasksByID[task.id] = task
        }
    }

    public func fetchTasks() throws -> [Task] {
        lock.withLock {
            tasksByID.values.sorted { $0.title < $1.title }
        }
    }

    public func upsertInstance(_ instance: TaskInstance) throws {
        lock.withLock {
            instancesByID[instance.instanceId] = instance
        }
    }

    public func fetchInstances(in range: DateInterval) throws -> [TaskInstance] {
        lock.withLock {
            instancesByID.values
                .filter {
                    plannerIntervalsOverlap(
                        start: $0.plannedStart,
                        end: $0.plannedEnd,
                        start: range.start,
                        end: range.end
                    )
                }
                .sorted { $0.plannedStart < $1.plannedStart }
        }
    }

    public func appendLog(_ log: ExecutionLog) throws {
        lock.withLock {
            logsByID[log.logId] = log
        }
    }

    public func fetchLogs(in range: DateInterval) throws -> [ExecutionLog] {
        lock.withLock {
            logsByID.values
                .filter {
                    let logEnd = $0.endedAt ?? $0.startedAt
                    return plannerIntervalsOverlap(
                        start: $0.startedAt,
                        end: logEnd,
                        start: range.start,
                        end: range.end
                    )
                }
                .sorted { $0.startedAt < $1.startedAt }
        }
    }
}
