import Foundation

public final class NotificationPlanner {
    public init() {}

    public func buildRequests(
        instances: [TaskInstance],
        now: Date,
        horizonHours: Int = 72,
        settings: NotificationPlannerSettings = NotificationPlannerSettings()
    ) -> [NotificationRequestDTO] {
        let horizonEnd = now.addingTimeInterval(TimeInterval(max(0, horizonHours) * 3600))

        var candidates: [NotificationRequestDTO] = []
        for instance in instances {
            switch instance.status {
            case .planned, .needsConfirm:
                let prePromptAt = instance.plannedStart.addingTimeInterval(TimeInterval(-instance.prePromptMinutes * 60))
                if instance.prePromptMinutes > 0 {
                    appendIfInRange(
                        &candidates,
                        fireAt: prePromptAt,
                        now: now,
                        horizonEnd: horizonEnd,
                        dto: makeDTO(
                            instance: instance,
                            kind: "preprompt",
                            fireAt: prePromptAt,
                            settings: settings,
                            body: "Upcoming task starts soon."
                        )
                    )
                }

                appendIfInRange(
                    &candidates,
                    fireAt: instance.plannedStart,
                    now: now,
                    horizonEnd: horizonEnd,
                    dto: makeDTO(
                        instance: instance,
                        kind: "start",
                        fireAt: instance.plannedStart,
                        settings: settings,
                        body: "Task should start now."
                    )
                )

                if settings.includeHardOverdueReminder {
                    let overdueAt = instance.plannedStart.addingTimeInterval(TimeInterval(instance.hardOverdueMinutes * 60))
                    appendIfInRange(
                        &candidates,
                        fireAt: overdueAt,
                        now: now,
                        horizonEnd: horizonEnd,
                        dto: makeDTO(
                            instance: instance,
                            kind: "overdue",
                            fireAt: overdueAt,
                            settings: settings,
                            body: "Task is overdue. Please confirm progress."
                        )
                    )
                }
            case .inProgress:
                if settings.includeHardOverdueReminder {
                    let overdueAt = instance.plannedStart.addingTimeInterval(TimeInterval(instance.hardOverdueMinutes * 60))
                    appendIfInRange(
                        &candidates,
                        fireAt: overdueAt,
                        now: now,
                        horizonEnd: horizonEnd,
                        dto: makeDTO(
                            instance: instance,
                            kind: "overdue",
                            fireAt: overdueAt,
                            settings: settings,
                            body: "Task is overdue. Please confirm progress."
                        )
                    )
                }
            case .done, .skipped:
                continue
            }
        }

        let sorted = candidates.sorted {
            if $0.fireAt == $1.fireAt {
                return $0.id < $1.id
            }
            return $0.fireAt < $1.fireAt
        }

        return Array(sorted.prefix(64))
    }

    private func appendIfInRange(
        _ list: inout [NotificationRequestDTO],
        fireAt: Date,
        now: Date,
        horizonEnd: Date,
        dto: NotificationRequestDTO
    ) {
        guard fireAt >= now, fireAt <= horizonEnd else { return }
        list.append(dto)
    }

    private func makeDTO(
        instance: TaskInstance,
        kind: String,
        fireAt: Date,
        settings: NotificationPlannerSettings,
        body: String
    ) -> NotificationRequestDTO {
        NotificationRequestDTO(
            id: "\(instance.instanceId.uuidString)-\(kind)",
            fireAt: fireAt,
            title: settings.defaultTitle,
            body: body,
            category: settings.category,
            actionsKey: settings.actionsKey
        )
    }
}
