import Foundation

public final class Scheduler {
    private var calendar: Calendar

    public init(calendar: Calendar? = nil) {
        if let calendar {
            self.calendar = calendar
        } else {
            var deterministic = Calendar(identifier: .gregorian)
            deterministic.timeZone = TimeZone(secondsFromGMT: 0)!
            self.calendar = deterministic
        }
    }

    public func detectOverlaps(instances: [TaskInstance], busy: [BusyBlock]) -> [ScheduleConflict] {
        var conflicts: [ScheduleConflict] = []
        let sortedInstances = instances.sorted { $0.plannedStart < $1.plannedStart }

        for lhsIndex in sortedInstances.indices {
            let lhs = sortedInstances[lhsIndex]

            for rhsIndex in sortedInstances.indices where rhsIndex > lhsIndex {
                let rhs = sortedInstances[rhsIndex]
                if plannerIntervalsOverlap(
                    start: lhs.plannedStart,
                    end: lhs.plannedEnd,
                    start: rhs.plannedStart,
                    end: rhs.plannedEnd
                ) {
                    conflicts.append(
                        ScheduleConflict(
                            kind: .instanceOverlap,
                            instanceId: lhs.instanceId,
                            otherInstanceId: rhs.instanceId,
                            message: "Instances \(lhs.instanceId) and \(rhs.instanceId) overlap."
                        )
                    )
                }
            }

            for block in busy where plannerIntervalsOverlap(
                start: lhs.plannedStart,
                end: lhs.plannedEnd,
                start: block.start,
                end: block.end
            ) {
                conflicts.append(
                    ScheduleConflict(
                        kind: .busyBlockOverlap,
                        instanceId: lhs.instanceId,
                        busyBlockId: block.id,
                        message: "Instance \(lhs.instanceId) overlaps a \(block.isHardConstraint ? "hard" : "soft") busy block."
                    )
                )
            }
        }

        return conflicts
    }

    public func shiftAfter(
        instances: [TaskInstance],
        from instanceId: UUID,
        deltaMinutes: Int
    ) -> [TaskInstance] {
        guard deltaMinutes != 0 else { return instances }

        let sorted = instances.sorted { $0.plannedStart < $1.plannedStart }
        guard let anchorIndex = sorted.firstIndex(where: { $0.instanceId == instanceId }) else {
            return instances
        }

        let shiftedIDs = Set(sorted[anchorIndex...].map(\.instanceId))
        let deltaSeconds = TimeInterval(deltaMinutes * 60)

        return instances.map { instance in
            guard shiftedIDs.contains(instance.instanceId) else { return instance }

            var updated = instance
            updated.plannedStart = updated.plannedStart.addingTimeInterval(deltaSeconds)
            updated.plannedEnd = updated.plannedEnd.addingTimeInterval(deltaSeconds)
            return updated
        }
    }

    public func reschedule(
        instances: [TaskInstance],
        busy: [BusyBlock],
        day: Date
    ) -> ScheduleResult {
        let dayInterval = calendar.dateInterval(of: .day, for: day) ?? DateInterval(start: day, duration: 24 * 3600)
        let hardBusy = busy
            .filter(\.isHardConstraint)
            .sorted { $0.start < $1.start }

        var explanations: [String] = []
        var overflowConflicts: [ScheduleConflict] = []
        var placed: [TaskInstance] = []

        for instance in instances.sorted(by: { $0.plannedStart < $1.plannedStart }) {
            let durationSeconds = max(0, instance.plannedEnd.timeIntervalSince(instance.plannedStart))
            var candidateStart = max(instance.plannedStart, dayInterval.start)
            let latestStart = dayInterval.end.addingTimeInterval(-durationSeconds)

            if durationSeconds == 0 {
                var zeroDurationInstance = instance
                zeroDurationInstance.plannedStart = min(max(candidateStart, dayInterval.start), dayInterval.end)
                zeroDurationInstance.plannedEnd = zeroDurationInstance.plannedStart
                placed.append(zeroDurationInstance)
                continue
            }

            var foundSlot = false
            while candidateStart <= latestStart {
                let candidateEnd = candidateStart.addingTimeInterval(durationSeconds)
                let blockingBusy = hardBusy.first {
                    plannerIntervalsOverlap(
                        start: candidateStart,
                        end: candidateEnd,
                        start: $0.start,
                        end: $0.end
                    )
                }

                let blockingPlaced = placed.first {
                    plannerIntervalsOverlap(
                        start: candidateStart,
                        end: candidateEnd,
                        start: $0.plannedStart,
                        end: $0.plannedEnd
                    )
                }

                if blockingBusy == nil, blockingPlaced == nil {
                    var updated = instance
                    if updated.plannedStart != candidateStart {
                        explanations.append("Shifted instance \(instance.instanceId) to avoid conflicts.")
                    }
                    updated.plannedStart = candidateStart
                    updated.plannedEnd = candidateEnd
                    placed.append(updated)
                    foundSlot = true
                    break
                }

                var nextCandidate = candidateStart.addingTimeInterval(60)
                if let blockingBusy {
                    nextCandidate = max(nextCandidate, blockingBusy.end)
                }
                if let blockingPlaced {
                    nextCandidate = max(nextCandidate, blockingPlaced.plannedEnd)
                }
                candidateStart = nextCandidate
            }

            if !foundSlot {
                explanations.append("Instance \(instance.instanceId) could not be placed within the day.")
                overflowConflicts.append(
                    ScheduleConflict(
                        kind: .unscheduled,
                        instanceId: instance.instanceId,
                        message: "No same-day slot available."
                    )
                )
                placed.append(instance)
            }
        }

        var conflicts = detectOverlaps(instances: placed, busy: busy)
        conflicts.append(contentsOf: overflowConflicts)
        return ScheduleResult(instances: placed, conflicts: conflicts, explanations: explanations)
    }
}
