import Foundation
import PlannerCore
import XCTest

final class PersistenceTests: XCTestCase {
    func testInMemoryCRUDTaskRoundTrip() throws {
        let repository = InMemoryPlannerRepository()
        let task = Task(title: "Task A", defaultEstimateMinutes: 30)

        try repository.upsertTask(task)
        let tasks = try repository.fetchTasks()

        XCTAssertEqual(tasks.count, 1)
        XCTAssertEqual(tasks.first, task)
    }

    func testInMemoryContinuous100WritesDoNotLoseData() throws {
        let repository = InMemoryPlannerRepository()
        for index in 0..<100 {
            try repository.upsertTask(
                Task(
                    id: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", index)) ?? UUID(),
                    title: "Task \(index)",
                    defaultEstimateMinutes: 25
                )
            )
        }
        XCTAssertEqual(try repository.fetchTasks().count, 100)
    }

    func testFileRepositoryPersistsAfterRebuild() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PlannerCoreTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let storeURL = directory.appendingPathComponent("planner_store.json")

        let task = Task(title: "Persistent Task", defaultEstimateMinutes: 40)

        do {
            let repository = try FilePlannerRepository(fileURL: storeURL)
            try repository.upsertTask(task)
        }

        let rebuilt = try FilePlannerRepository(fileURL: storeURL)
        let tasks = try rebuilt.fetchTasks()
        XCTAssertEqual(tasks, [task])
    }
}
