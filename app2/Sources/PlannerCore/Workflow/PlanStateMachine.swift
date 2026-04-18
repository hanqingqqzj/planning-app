import Foundation

public final class PlanStateMachine {
    private let scheduler: Scheduler
    private let noResponseThreshold: Int
    private var noResponseCounts: [UUID: Int] = [:]

    public init(
        scheduler: Scheduler = Scheduler(),
        noResponseThreshold: Int = 3
    ) {
        self.scheduler = scheduler
        self.noResponseThreshold = max(1, noResponseThreshold)
    }

    public func apply(
        action: PlanAction,
        instances: [TaskInstance],
        tasks: [Task],
        busy: [BusyBlock],
        now: Date
    ) -> ScheduleResult {
        switch action {
        case .start(let instanceID):
            noResponseCounts[instanceID] = 0
            let updated = updateStatus(instanceID: instanceID, status: .inProgress, in: instances)
            return result(instances: updated, busy: busy, explanations: ["Started instance \(instanceID)."])

        case .snooze(let instanceID, let minutes):
            noResponseCounts[instanceID] = 0
            return snooze(
                instanceID: instanceID,
                minutes: minutes,
                resetNoResponse: true,
                instances: instances,
                tasks: tasks,
                busy: busy,
                now: now
            )

        case .skip(let instanceID):
            noResponseCounts[instanceID] = 0
            let updated = updateStatus(instanceID: instanceID, status: .skipped, in: instances)
            return result(instances: updated, busy: busy, explanations: ["Skipped instance \(instanceID)."])

        case .insertEmergency(_, let minutes, let at):
            let emergencyTaskID = UUID()
            let emergencyInstance = TaskInstance(
                taskId: emergencyTaskID,
                plannedStart: at,
                plannedEnd: at.addingTimeInterval(TimeInterval(max(0, minutes) * 60)),
                status: .planned,
                prePromptMinutes: 0,
                hardOverdueMinutes: 0
            )

            var combined = instances
            combined.append(emergencyInstance)
            var scheduled = scheduler.reschedule(instances: combined, busy: busy, day: at)
            scheduled.explanations.insert("Inserted emergency instance \(emergencyInstance.instanceId).", at: 0)
            return scheduled

        case .noResponse(let instanceID):
            let count = (noResponseCounts[instanceID] ?? 0) + 1
            noResponseCounts[instanceID] = count

            if count >= noResponseThreshold {
                let updated = updateStatus(instanceID: instanceID, status: .needsConfirm, in: instances)
                return result(
                    instances: updated,
                    busy: busy,
                    explanations: ["Instance \(instanceID) needs confirmation after \(count) no-response events."]
                )
            }

            return snooze(
                instanceID: instanceID,
                minutes: 10,
                resetNoResponse: false,
                instances: instances,
                tasks: tasks,
                busy: busy,
                now: now,
                extraExplanation: "Auto-snoozed instance \(instanceID) due to no response (\(count)/\(noResponseThreshold))."
            )
        }
    }

    private func snooze(
        instanceID: UUID,
        minutes: Int,
        resetNoResponse: Bool,
        instances: [TaskInstance],
        tasks: [Task],
        busy: [BusyBlock],
        now: Date,
        extraExplanation: String? = nil
    ) -> ScheduleResult {
        guard minutes != 0 else {
            return result(instances: instances, busy: busy, explanations: ["Snooze minutes was 0; no changes applied."])
        }

        let sorted = instances.sorted { $0.plannedStart < $1.plannedStart }
        guard let anchorIndex = sorted.firstIndex(where: { $0.instanceId == instanceID }) else {
            return result(instances: instances, busy: busy, explanations: ["Instance \(instanceID) not found."])
        }

        let movableTaskIDs = Set(tasks.filter(\.isMovable).map(\.id))
        let affectedIDs = Set(sorted[anchorIndex...].compactMap { instance in
            if instance.instanceId == instanceID {
                return instance.instanceId
            }
            return movableTaskIDs.contains(instance.taskId) ? instance.instanceId : nil
        })

        let delta = TimeInterval(minutes * 60)
        let shifted = instances.map { instance in
            guard affectedIDs.contains(instance.instanceId) else { return instance }
            var updated = instance
            updated.plannedStart = updated.plannedStart.addingTimeInterval(delta)
            updated.plannedEnd = updated.plannedEnd.addingTimeInterval(delta)
            return updated
        }

        if resetNoResponse {
            noResponseCounts[instanceID] = 0
        }

        var explanations: [String] = []
        explanations.insert("Snoozed instance \(instanceID) by \(minutes) minutes.", at: 0)
        if let extraExplanation {
            explanations.insert(extraExplanation, at: 0)
        }
        return ScheduleResult(
            instances: shifted,
            conflicts: scheduler.detectOverlaps(instances: shifted, busy: busy),
            explanations: explanations
        )
    }

    private func updateStatus(
        instanceID: UUID,
        status: TaskInstanceStatus,
        in instances: [TaskInstance]
    ) -> [TaskInstance] {
        instances.map { instance in
            guard instance.instanceId == instanceID else { return instance }
            var updated = instance
            updated.status = status
            return updated
        }
    }

    private func result(
        instances: [TaskInstance],
        busy: [BusyBlock],
        explanations: [String]
    ) -> ScheduleResult {
        ScheduleResult(
            instances: instances,
            conflicts: scheduler.detectOverlaps(instances: instances, busy: busy),
            explanations: explanations
        )
    }
}
