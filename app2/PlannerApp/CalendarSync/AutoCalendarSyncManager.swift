#if canImport(EventKit) && canImport(Foundation)
import EventKit
import Foundation
import PlannerCore

enum CalendarSyncError: LocalizedError {
    case calendarAccessDenied

    var errorDescription: String? {
        switch self {
        case .calendarAccessDenied:
            return "Calendar access was denied."
        }
    }
}

struct CalendarEventSnapshot: Equatable, Identifiable {
    let id: String
    let title: String
    let startDate: Date
    let endDate: Date
    let notes: String
    let calendarTitle: String
    let isAllDay: Bool
    let lastModifiedDate: Date?
    let repeatRule: TaskRepeatRule

    init(
        id: String,
        title: String,
        startDate: Date,
        endDate: Date,
        notes: String,
        calendarTitle: String,
        isAllDay: Bool,
        lastModifiedDate: Date?,
        repeatRule: TaskRepeatRule
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.notes = notes
        self.calendarTitle = calendarTitle
        self.isAllDay = isAllDay
        self.lastModifiedDate = lastModifiedDate
        self.repeatRule = repeatRule
    }
}

protocol CalendarSyncManaging {
    func requestAccessIfNeeded() async -> Bool
    func upsertEvent(
        for instance: TaskInstance,
        taskTitle: String,
        existingEventIdentifier: String?,
        calendarTitle: String?,
        repeatRule: TaskRepeatRule
    ) async throws -> String?
    func fetchEvents(in interval: DateInterval) async throws -> [CalendarEventSnapshot]
}

actor AutoCalendarSyncManager: CalendarSyncManaging {
    private let store: EKEventStore

    init(store: EKEventStore = EKEventStore()) {
        self.store = store
    }

    func requestAccessIfNeeded() async -> Bool {
        if hasCalendarAccess() {
            return true
        }

        return await withCheckedContinuation { continuation in
            if #available(iOS 17.0, macOS 14.0, *) {
                store.requestFullAccessToEvents { granted, _ in
                    continuation.resume(returning: granted)
                }
            } else {
                store.requestAccess(to: .event) { granted, _ in
                    continuation.resume(returning: granted)
                }
            }
        }
    }

    func upsertEvent(
        for instance: TaskInstance,
        taskTitle: String,
        existingEventIdentifier: String?,
        calendarTitle: String?,
        repeatRule: TaskRepeatRule
    ) async throws -> String? {
        guard await requestAccessIfNeeded() else {
            throw CalendarSyncError.calendarAccessDenied
        }

        let event: EKEvent
        if
            let existingEventIdentifier,
            let existingEvent = store.event(withIdentifier: existingEventIdentifier)
        {
            event = existingEvent
        } else {
            event = EKEvent(eventStore: store)
        }

        event.calendar = calendar(named: calendarTitle) ?? store.defaultCalendarForNewEvents
        event.title = title(for: taskTitle, status: instance.status)
        event.startDate = instance.plannedStart
        event.endDate = max(instance.plannedEnd, instance.plannedStart.addingTimeInterval(60))
        event.notes = notes(for: instance)
        event.recurrenceRules = recurrenceRules(from: repeatRule, referenceDate: instance.plannedStart)

        try store.save(event, span: .thisEvent, commit: true)
        return event.eventIdentifier
    }

    func fetchEvents(in interval: DateInterval) async throws -> [CalendarEventSnapshot] {
        guard await requestAccessIfNeeded() else {
            throw CalendarSyncError.calendarAccessDenied
        }

        let predicate = store.predicateForEvents(
            withStart: interval.start,
            end: interval.end,
            calendars: nil
        )
        let events = store.events(matching: predicate)

        let snapshots = events.compactMap { event -> CalendarEventSnapshot? in
            guard let eventID = event.eventIdentifier else { return nil }
            guard let start = event.startDate else { return nil }
            let rawEnd = event.endDate ?? start.addingTimeInterval(60)
            let end = max(rawEnd, start.addingTimeInterval(60))
            return CalendarEventSnapshot(
                id: eventID,
                title: event.title ?? "Untitled",
                startDate: start,
                endDate: end,
                notes: event.notes ?? "",
                calendarTitle: event.calendar?.title ?? "个人",
                isAllDay: event.isAllDay,
                lastModifiedDate: event.lastModifiedDate,
                repeatRule: repeatRule(from: event, referenceDate: start)
            )
        }

        return snapshots.sorted {
            if $0.startDate == $1.startDate {
                return $0.id < $1.id
            }
            return $0.startDate < $1.startDate
        }
    }

    private func hasCalendarAccess() -> Bool {
        let status = EKEventStore.authorizationStatus(for: .event)
        if #available(iOS 17.0, macOS 14.0, *) {
            return status == .fullAccess || status == .writeOnly
        } else {
            return status == .authorized
        }
    }

    private func title(for taskTitle: String, status: TaskInstanceStatus) -> String {
        if status == .done {
            return "✓ \(taskTitle)"
        }
        return taskTitle
    }

    private func notes(for instance: TaskInstance) -> String {
        [
            "PlannerApp Auto Synced",
            "instanceId=\(instance.instanceId.uuidString)",
            "status=\(instance.status.rawValue)"
        ].joined(separator: "\n")
    }

    private func calendar(named rawName: String?) -> EKCalendar? {
        let trimmed = (rawName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return store.defaultCalendarForNewEvents
        }

        let calendars = store.calendars(for: .event)
        if let exact = calendars.first(where: { $0.title.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return exact
        }
        return store.defaultCalendarForNewEvents
    }

    private func recurrenceRules(from rule: TaskRepeatRule, referenceDate: Date) -> [EKRecurrenceRule]? {
        switch rule {
        case .never:
            return nil
        case .everyDay:
            return [EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: nil)]
        case .everyWeek:
            return [weeklyRule(interval: 1, weekdays: [weekday(from: referenceDate)])]
        case .every2Weeks:
            return [weeklyRule(interval: 2, weekdays: [weekday(from: referenceDate)])]
        case .everyMonth:
            return [EKRecurrenceRule(recurrenceWith: .monthly, interval: 1, end: nil)]
        case .everyYear:
            return [EKRecurrenceRule(recurrenceWith: .yearly, interval: 1, end: nil)]
        case .custom(let custom):
            switch custom.frequency {
            case .weekly:
                let weekdays = custom.weekdays.isEmpty ? [weekday(from: referenceDate)] : custom.weekdays
                return [weeklyRule(interval: custom.interval, weekdays: Array(weekdays))]
            case .monthly:
                let weekdays = custom.weekdays.isEmpty ? [weekday(from: referenceDate)] : custom.weekdays
                let days = weekdays.sorted { $0.rawValue < $1.rawValue }.map { day in
                    EKRecurrenceDayOfWeek(dayOfTheWeek(from: day))
                }
                return [EKRecurrenceRule(
                    recurrenceWith: .monthly,
                    interval: max(1, custom.interval),
                    daysOfTheWeek: days,
                    daysOfTheMonth: nil,
                    monthsOfTheYear: nil,
                    weeksOfTheYear: nil,
                    daysOfTheYear: nil,
                    setPositions: nil,
                    end: nil
                )]
            }
        }
    }

    private func repeatRule(from event: EKEvent, referenceDate: Date) -> TaskRepeatRule {
        guard let rule = event.recurrenceRules?.first else { return .never }

        switch rule.frequency {
        case .daily:
            return .everyDay
        case .weekly:
            let interval = max(1, Int(rule.interval))
            let weekdays = weekdays(from: rule.daysOfTheWeek)
            if interval == 1, weekdays == [weekday(from: referenceDate)] {
                return .everyWeek
            }
            if interval == 2, weekdays == [weekday(from: referenceDate)] {
                return .every2Weeks
            }
            return .custom(
                TaskRepeatCustomRule(
                    frequency: .weekly,
                    interval: interval,
                    weekdays: Set(weekdays)
                )
            )
        case .monthly:
            let interval = max(1, Int(rule.interval))
            let weekdays = weekdays(from: rule.daysOfTheWeek)
            if interval == 1, weekdays.isEmpty {
                return .everyMonth
            }
            return .custom(
                TaskRepeatCustomRule(
                    frequency: .monthly,
                    interval: interval,
                    weekdays: Set(weekdays.isEmpty ? [weekday(from: referenceDate)] : weekdays)
                )
            )
        case .yearly:
            return .everyYear
        @unknown default:
            return .never
        }
    }

    private func weeklyRule(interval: Int, weekdays: [Weekday]) -> EKRecurrenceRule {
        let mappedDays = weekdays.sorted { $0.rawValue < $1.rawValue }.map {
            EKRecurrenceDayOfWeek(dayOfTheWeek(from: $0))
        }

        return EKRecurrenceRule(
            recurrenceWith: .weekly,
            interval: max(1, interval),
            daysOfTheWeek: mappedDays,
            daysOfTheMonth: nil,
            monthsOfTheYear: nil,
            weeksOfTheYear: nil,
            daysOfTheYear: nil,
            setPositions: nil,
            end: nil
        )
    }

    private func weekday(from date: Date) -> Weekday {
        let value = Calendar.current.component(.weekday, from: date)
        switch value {
        case 2: return .monday
        case 3: return .tuesday
        case 4: return .wednesday
        case 5: return .thursday
        case 6: return .friday
        case 7: return .saturday
        default: return .sunday
        }
    }

    private func dayOfTheWeek(from weekday: Weekday) -> EKWeekday {
        switch weekday {
        case .monday: return .monday
        case .tuesday: return .tuesday
        case .wednesday: return .wednesday
        case .thursday: return .thursday
        case .friday: return .friday
        case .saturday: return .saturday
        case .sunday: return .sunday
        }
    }

    private func weekdays(from values: [EKRecurrenceDayOfWeek]?) -> [Weekday] {
        guard let values else { return [] }
        return values.compactMap { value in
            switch value.dayOfTheWeek {
            case .monday: return .monday
            case .tuesday: return .tuesday
            case .wednesday: return .wednesday
            case .thursday: return .thursday
            case .friday: return .friday
            case .saturday: return .saturday
            case .sunday: return .sunday
            @unknown default: return nil
            }
        }
    }
}
#endif
