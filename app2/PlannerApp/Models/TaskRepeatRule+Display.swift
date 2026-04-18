#if canImport(Foundation)
import Foundation
import PlannerCore

extension TaskRepeatRule {
    var displayTitle: String {
        switch self {
        case .never:
            return "Never"
        case .everyDay:
            return "Every Day"
        case .everyWeek:
            return "Every Week"
        case .every2Weeks:
            return "Every 2 Weeks"
        case .everyMonth:
            return "Every Month"
        case .everyYear:
            return "Every Year"
        case .custom(let rule):
            let days = rule.weekdays
                .sorted { $0.rawValue < $1.rawValue }
                .map(\.shortDisplayTitle)
                .joined(separator: " ")
            let base = rule.frequency == .weekly ? "Weekly" : "Monthly"
            return days.isEmpty ? "Custom \(base)" : "Custom \(base) · \(days)"
        }
    }

    var isCustom: Bool {
        if case .custom = self {
            return true
        }
        return false
    }
}

extension TaskRepeatFrequency {
    var displayTitle: String {
        switch self {
        case .weekly:
            return "Weekly"
        case .monthly:
            return "Monthly"
        }
    }

    var unitTitle: String {
        switch self {
        case .weekly:
            return "week(s)"
        case .monthly:
            return "month(s)"
        }
    }
}

extension Weekday {
    var displayTitle: String {
        switch self {
        case .monday:
            return "周一"
        case .tuesday:
            return "周二"
        case .wednesday:
            return "周三"
        case .thursday:
            return "周四"
        case .friday:
            return "周五"
        case .saturday:
            return "周六"
        case .sunday:
            return "周日"
        }
    }

    var shortDisplayTitle: String {
        switch self {
        case .monday:
            return "Mon"
        case .tuesday:
            return "Tue"
        case .wednesday:
            return "Wed"
        case .thursday:
            return "Thu"
        case .friday:
            return "Fri"
        case .saturday:
            return "Sat"
        case .sunday:
            return "Sun"
        }
    }
}
#endif
