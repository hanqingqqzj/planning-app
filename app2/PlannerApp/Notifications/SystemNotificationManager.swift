#if canImport(Foundation) && canImport(UserNotifications)
import Foundation
import PlannerCore
import UserNotifications

protocol NotificationManaging {
    func requestAuthorization() async -> Bool
    func authorizationStatus() async -> UNAuthorizationStatus
    func schedule(requests: [NotificationRequestDTO]) async throws
}

struct SystemNotificationManager: NotificationManaging {
    private let center: UNUserNotificationCenter
    private let calendar: Calendar

    init(
        center: UNUserNotificationCenter = .current(),
        calendar: Calendar = Calendar.current
    ) {
        self.center = center
        self.calendar = calendar
    }

    func requestAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                continuation.resume(returning: granted)
            }
        }
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await withCheckedContinuation { continuation in
            center.getNotificationSettings { settings in
                continuation.resume(returning: settings.authorizationStatus)
            }
        }
    }

    func schedule(requests: [NotificationRequestDTO]) async throws {
        registerCategories(from: requests)
        center.removeAllPendingNotificationRequests()

        for request in requests {
            let content = UNMutableNotificationContent()
            content.title = request.title
            content.body = request.body
            content.sound = .default
            content.categoryIdentifier = request.category
            content.userInfo = ["actionsKey": request.actionsKey]

            var components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: request.fireAt)
            components.timeZone = calendar.timeZone

            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let notification = UNNotificationRequest(identifier: request.id, content: content, trigger: trigger)
            try await add(notification)
        }
    }

    private func add(_ request: UNNotificationRequest) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            center.add(request) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }

    private func registerCategories(from requests: [NotificationRequestDTO]) {
        let categoryIDs = Set(requests.map(\.category))
        guard !categoryIDs.isEmpty else { return }

        let actions = [
            UNNotificationAction(identifier: "START_ACTION", title: "Start", options: [.foreground]),
            UNNotificationAction(identifier: "SNOOZE_10_ACTION", title: "Snooze 10m", options: []),
            UNNotificationAction(identifier: "SNOOZE_30_ACTION", title: "Snooze 30m", options: []),
            UNNotificationAction(identifier: "OPEN_APP_ACTION", title: "Open App", options: [.foreground])
        ]

        let categories = Set(
            categoryIDs.map {
                UNNotificationCategory(identifier: $0, actions: actions, intentIdentifiers: [], options: [])
            }
        )
        center.setNotificationCategories(categories)
    }
}
#endif
