import Foundation
import PlannerCore
import XCTest

final class SchedulerTests: XCTestCase {
    func testDetectOverlapsReportsConflict() {
        let scheduler = Scheduler()
        let a = TaskInstance(taskId: UUID(), plannedStart: makeDate(hour: 9), plannedEnd: makeDate(hour: 10))
        let b = TaskInstance(taskId: UUID(), plannedStart: makeDate(hour: 9, minute: 30), plannedEnd: makeDate(hour: 11))

        let conflicts = scheduler.detectOverlaps(instances: [a, b], busy: [])

        XCTAssertFalse(conflicts.isEmpty)
        XCTAssertTrue(conflicts.contains(where: { $0.kind == .instanceOverlap }))
    }

    func testShiftAfterMovesAnchorAndFollowingBy30Minutes() {
        let scheduler = Scheduler()
        let first = TaskInstance(taskId: UUID(), plannedStart: makeDate(hour: 9), plannedEnd: makeDate(hour: 10))
        let second = TaskInstance(taskId: UUID(), plannedStart: makeDate(hour: 10), plannedEnd: makeDate(hour: 11))
        let third = TaskInstance(taskId: UUID(), plannedStart: makeDate(hour: 11), plannedEnd: makeDate(hour: 12))

        let shifted = scheduler.shiftAfter(
            instances: [first, second, third],
            from: second.instanceId,
            deltaMinutes: 30
        )

        let shiftedFirst = shifted.first(where: { $0.instanceId == first.instanceId })!
        let shiftedSecond = shifted.first(where: { $0.instanceId == second.instanceId })!
        let shiftedThird = shifted.first(where: { $0.instanceId == third.instanceId })!

        XCTAssertEqual(shiftedFirst.plannedStart, first.plannedStart)
        XCTAssertEqual(shiftedSecond.plannedStart, makeDate(hour: 10, minute: 30))
        XCTAssertEqual(shiftedThird.plannedStart, makeDate(hour: 11, minute: 30))
    }

    func testRescheduleAvoidsHardConstraintBlock() {
        let scheduler = Scheduler()
        let day = makeDate(hour: 0)

        let one = TaskInstance(taskId: UUID(), plannedStart: makeDate(hour: 13, minute: 30), plannedEnd: makeDate(hour: 14, minute: 30))
        let two = TaskInstance(taskId: UUID(), plannedStart: makeDate(hour: 14, minute: 30), plannedEnd: makeDate(hour: 15, minute: 30))

        let hardBlock = BusyBlock(
            start: makeDate(hour: 14),
            end: makeDate(hour: 15),
            isHardConstraint: true,
            source: .calendar
        )

        let result = scheduler.reschedule(instances: [one, two], busy: [hardBlock], day: day)

        for instance in result.instances {
            XCTAssertFalse(
                testIntervalsOverlap(
                    start: instance.plannedStart,
                    end: instance.plannedEnd,
                    start: hardBlock.start,
                    end: hardBlock.end
                )
            )
        }
    }
}
