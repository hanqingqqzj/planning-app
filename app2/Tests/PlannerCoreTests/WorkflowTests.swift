import Foundation
import PlannerCore
import XCTest

final class WorkflowTests: XCTestCase {
    func testSnoozeShiftsCurrentAndMovableFollowingInstances() {
        let scheduler = Scheduler()
        let machine = PlanStateMachine(scheduler: scheduler)

        let movableTask = Task(title: "Movable", defaultEstimateMinutes: 60, isMovable: true)
        let fixedTask = Task(title: "Fixed", defaultEstimateMinutes: 60, isMovable: false)

        let current = TaskInstance(taskId: movableTask.id, plannedStart: makeDate(hour: 9), plannedEnd: makeDate(hour: 10))
        let movableFollowing = TaskInstance(taskId: movableTask.id, plannedStart: makeDate(hour: 10), plannedEnd: makeDate(hour: 11))
        let fixedFollowing = TaskInstance(taskId: fixedTask.id, plannedStart: makeDate(hour: 11), plannedEnd: makeDate(hour: 12))

        let result = machine.apply(
            action: .snooze(current.instanceId, minutes: 10),
            instances: [current, movableFollowing, fixedFollowing],
            tasks: [movableTask, fixedTask],
            busy: [],
            now: makeDate(hour: 9)
        )

        let updatedCurrent = result.instances.first(where: { $0.instanceId == current.instanceId })!
        let updatedMovable = result.instances.first(where: { $0.instanceId == movableFollowing.instanceId })!
        let updatedFixed = result.instances.first(where: { $0.instanceId == fixedFollowing.instanceId })!

        XCTAssertEqual(updatedCurrent.plannedStart, makeDate(hour: 9, minute: 10))
        XCTAssertEqual(updatedMovable.plannedStart, makeDate(hour: 10, minute: 10))
        XCTAssertEqual(updatedFixed.plannedStart, fixedFollowing.plannedStart)
    }

    func testInsertEmergencyReschedulesWithoutHardOverlap() {
        let scheduler = Scheduler()
        let machine = PlanStateMachine(scheduler: scheduler)

        let task = Task(title: "Base", defaultEstimateMinutes: 60, isMovable: true)
        let existing = TaskInstance(taskId: task.id, plannedStart: makeDate(hour: 13), plannedEnd: makeDate(hour: 14))

        let hard = BusyBlock(
            start: makeDate(hour: 14),
            end: makeDate(hour: 15),
            isHardConstraint: true,
            source: .locked
        )

        let result = machine.apply(
            action: .insertEmergency(title: "Urgent", minutes: 30, at: makeDate(hour: 14)),
            instances: [existing],
            tasks: [task],
            busy: [hard],
            now: makeDate(hour: 13)
        )

        XCTAssertEqual(result.instances.count, 2)
        for instance in result.instances {
            XCTAssertFalse(
                testIntervalsOverlap(
                    start: instance.plannedStart,
                    end: instance.plannedEnd,
                    start: hard.start,
                    end: hard.end
                )
            )
        }
    }

    func testNoResponseReachesThresholdAndEntersNeedsConfirm() {
        let scheduler = Scheduler()
        let machine = PlanStateMachine(scheduler: scheduler, noResponseThreshold: 2)

        let task = Task(title: "Respond", defaultEstimateMinutes: 30, isMovable: true)
        let instance = TaskInstance(taskId: task.id, plannedStart: makeDate(hour: 9), plannedEnd: makeDate(hour: 9, minute: 30))

        let first = machine.apply(
            action: .noResponse(instance.instanceId),
            instances: [instance],
            tasks: [task],
            busy: [],
            now: makeDate(hour: 9)
        )

        let firstStatus = first.instances.first!.status
        XCTAssertNotEqual(firstStatus, .needsConfirm)

        let second = machine.apply(
            action: .noResponse(instance.instanceId),
            instances: first.instances,
            tasks: [task],
            busy: [],
            now: makeDate(hour: 9, minute: 5)
        )

        XCTAssertEqual(second.instances.first!.status, .needsConfirm)
    }
}
