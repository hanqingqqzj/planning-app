import Foundation

public final class FilePlannerRepository: PlannerRepository {
    private struct PlannerStoreSnapshot: Codable, Equatable {
        var tasks: [Task]
        var instances: [TaskInstance]
        var logs: [ExecutionLog]
    }

    public enum FileRepositoryError: Error {
        case invalidParentDirectory
    }

    private let fileURL: URL
    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let lock = NSLock()
    private var snapshot: PlannerStoreSnapshot

    public init(
        fileURL: URL,
        fileManager: FileManager = .default,
        encoder: JSONEncoder = JSONEncoder(),
        decoder: JSONDecoder = JSONDecoder()
    ) throws {
        self.fileURL = fileURL
        self.fileManager = fileManager
        self.encoder = encoder
        self.decoder = decoder
        self.snapshot = try Self.loadSnapshot(fileURL: fileURL, fileManager: fileManager, decoder: decoder)
    }

    public func upsertTask(_ task: Task) throws {
        try lock.withLock {
            if let index = snapshot.tasks.firstIndex(where: { $0.id == task.id }) {
                snapshot.tasks[index] = task
            } else {
                snapshot.tasks.append(task)
            }
            try persistLocked()
        }
    }

    public func fetchTasks() throws -> [Task] {
        lock.withLock {
            snapshot.tasks.sorted { $0.title < $1.title }
        }
    }

    public func upsertInstance(_ instance: TaskInstance) throws {
        try lock.withLock {
            if let index = snapshot.instances.firstIndex(where: { $0.instanceId == instance.instanceId }) {
                snapshot.instances[index] = instance
            } else {
                snapshot.instances.append(instance)
            }
            try persistLocked()
        }
    }

    public func fetchInstances(in range: DateInterval) throws -> [TaskInstance] {
        lock.withLock {
            snapshot.instances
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
        try lock.withLock {
            if let index = snapshot.logs.firstIndex(where: { $0.logId == log.logId }) {
                snapshot.logs[index] = log
            } else {
                snapshot.logs.append(log)
            }
            try persistLocked()
        }
    }

    public func fetchLogs(in range: DateInterval) throws -> [ExecutionLog] {
        lock.withLock {
            snapshot.logs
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

    private static func loadSnapshot(
        fileURL: URL,
        fileManager: FileManager,
        decoder: JSONDecoder
    ) throws -> PlannerStoreSnapshot {
        guard fileManager.fileExists(atPath: fileURL.path) else {
            return PlannerStoreSnapshot(tasks: [], instances: [], logs: [])
        }
        let data = try Data(contentsOf: fileURL)
        return try decoder.decode(PlannerStoreSnapshot.self, from: data)
    }

    private func persistLocked() throws {
        guard let parentDirectory = fileURL.deletingLastPathComponent() as URL? else {
            throw FileRepositoryError.invalidParentDirectory
        }

        try fileManager.createDirectory(at: parentDirectory, withIntermediateDirectories: true)

        let data = try encoder.encode(snapshot)
        let tempURL = parentDirectory.appendingPathComponent(".planner_store_\(UUID().uuidString).tmp")

        do {
            try data.write(to: tempURL)

            if fileManager.fileExists(atPath: fileURL.path) {
                _ = try fileManager.replaceItemAt(fileURL, withItemAt: tempURL)
            } else {
                try fileManager.moveItem(at: tempURL, to: fileURL)
            }
        } catch {
            if fileManager.fileExists(atPath: tempURL.path) {
                try? fileManager.removeItem(at: tempURL)
            }
            throw error
        }
    }
}
