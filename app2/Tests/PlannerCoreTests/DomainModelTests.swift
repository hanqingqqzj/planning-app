import Foundation
import PlannerCore
import XCTest

final class DomainModelTests: XCTestCase {
    func testTaskInstancePlannedDurationIsCorrect() {
        let instance = TaskInstance(
            taskId: UUID(),
            plannedStart: makeDate(hour: 9, minute: 0),
            plannedEnd: makeDate(hour: 10, minute: 30)
        )

        XCTAssertEqual(instance.plannedDurationMinutes(), 90)
    }

    func testExecutionLogActualDurationSubtractsPauseSegments() {
        let log = ExecutionLog(
            instanceId: UUID(),
            startedAt: makeDate(hour: 9, minute: 0),
            endedAt: makeDate(hour: 10, minute: 30),
            pauseSegments: [
                PauseSegment(start: makeDate(hour: 9, minute: 30), end: makeDate(hour: 9, minute: 45))
            ]
        )

        XCTAssertEqual(log.actualDurationMinutes(), 75)
    }

    func testCodableRoundTripKeepsEquality() throws {
        let task = Task(
            id: UUID(),
            title: "Focus",
            categoryId: UUID(),
            defaultEstimateMinutes: 45,
            isMovable: true,
            isSplittable: false,
            prePromptMinutes: 10,
            hardOverdueMinutes: 120,
            recurrence: .weekly(days: [.monday, .wednesday])
        )

        let encoder = JSONEncoder()
        let decoder = JSONDecoder()

        let encoded = try encoder.encode(task)
        let decoded = try decoder.decode(Task.self, from: encoded)

        XCTAssertEqual(task, decoded)
    }
}
