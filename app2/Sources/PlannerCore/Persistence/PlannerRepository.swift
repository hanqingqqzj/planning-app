import Foundation

public protocol PlannerRepository {
    func upsertTask(_ task: Task) throws
    func fetchTasks() throws -> [Task]
    func upsertInstance(_ instance: TaskInstance) throws
    func fetchInstances(in range: DateInterval) throws -> [TaskInstance]
    func appendLog(_ log: ExecutionLog) throws
    func fetchLogs(in range: DateInterval) throws -> [ExecutionLog]
}
