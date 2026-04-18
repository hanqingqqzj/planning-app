import Foundation
import PlannerCore
import XCTest

final class NotificationPlannerTests: XCTestCase {
    func testKeepsEarliest64WhenCandidatesExceedLimit() {
        let planner = NotificationPlanner()
        let now = makeDate(hour: 8)

        let instances: [TaskInstance] = (0..<30).map { index in
            let start = now.addingTimeInterval(TimeInterval((index + 1) * 10 * 60))
            return TaskInstance(
                taskId: UUID(),
                plannedStart: start,
                plannedEnd: start.addingTimeInterval(30 * 60),
                status: .planned,
                prePromptMinutes: 5,
                hardOverdueMinutes: 120
            )
        }

        let requests = planner.buildRequests(instances: instances, now: now)

        XCTAssertEqual(requests.count, 64)
        XCTAssertEqual(requests, requests.sorted {
            if $0.fireAt == $1.fireAt {
                return $0.id < $1.id
            }
            return $0.fireAt < $1.fireAt
        })
    }

    func testSortOrderIsAscendingByFireAt() {
        let planner = NotificationPlanner()
        let now = makeDate(hour: 8)

        let a = TaskInstance(taskId: UUID(), plannedStart: now.addingTimeInterval(3_600), plannedEnd: now.addingTimeInterval(5_400), prePromptMinutes: 0)
        let b = TaskInstance(taskId: UUID(), plannedStart: now.addingTimeInterval(1_800), plannedEnd: now.addingTimeInterval(3_600), prePromptMinutes: 0)

        let requests = planner.buildRequests(instances: [a, b], now: now, settings: NotificationPlannerSettings(includeHardOverdueReminder: false))

        XCTAssertEqual(requests.map(\.fireAt), requests.map(\.fireAt).sorted())
    }

    func testHardOverdueReminderGeneratedWhenEnabled() {
        let planner = NotificationPlanner()
        let now = makeDate(hour: 8)
        let start = now.addingTimeInterval(60 * 60)

        let instance = TaskInstance(
            taskId: UUID(),
            plannedStart: start,
            plannedEnd: start.addingTimeInterval(30 * 60),
            prePromptMinutes: 0,
            hardOverdueMinutes: 120
        )

        let requests = planner.buildRequests(
            instances: [instance],
            now: now,
            settings: NotificationPlannerSettings(includeHardOverdueReminder: true)
        )

        XCTAssertTrue(requests.contains(where: {
            $0.id.hasSuffix("-overdue")
                && $0.fireAt == start.addingTimeInterval(120 * 60)
        }))
    }
}
