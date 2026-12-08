import Foundation
import UserNotifications

enum NotificationAuthorization: Equatable {
    case notDetermined, authorized, denied
}

/// A local notification: shown now (`fireDate` nil) or at a calendar time.
struct LocalNotification: Equatable {
    var id: String
    var title: String
    var body: String
    var fireDate: Date?
    var userInfo: [String: String]
}

/// UserNotifications behind a protocol so the moment and reminder logic is testable.
@MainActor
protocol NotificationCenterClient: AnyObject {
    func authorizationStatus() async -> NotificationAuthorization
    /// Shows the system prompt. Only `PermissionCoordinator` calls this (REQ-MOM-004).
    func requestAuthorization() async -> Bool
    func add(_ notification: LocalNotification) async
    func pendingIdentifiers() async -> [String]
    func removePending(_ ids: [String])
}

final class SystemNotificationCenter: NotificationCenterClient {
    private var center: UNUserNotificationCenter { .current() }

    func authorizationStatus() async -> NotificationAuthorization {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        default: return .authorized
        }
    }

    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    func add(_ notification: LocalNotification) async {
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = notification.body
        content.sound = .default
        content.userInfo = notification.userInfo
        var trigger: UNNotificationTrigger?
        if let date = notification.fireDate {
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        }
        try? await center.add(UNNotificationRequest(identifier: notification.id, content: content, trigger: trigger))
    }

    func pendingIdentifiers() async -> [String] {
        await center.pendingNotificationRequests().map(\.identifier)
    }

    func removePending(_ ids: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }
}

/// For tests and previews: no system calls.
final class InMemoryNotificationCenter: NotificationCenterClient {
    var status: NotificationAuthorization
    var grants: Bool
    private(set) var requestCount = 0
    private(set) var added: [LocalNotification] = []
    private(set) var pending: [String: LocalNotification] = [:]

    init(status: NotificationAuthorization = .notDetermined, grants: Bool = true) {
        self.status = status
        self.grants = grants
    }

    func authorizationStatus() async -> NotificationAuthorization { status }

    func requestAuthorization() async -> Bool {
        requestCount += 1
        status = grants ? .authorized : .denied
        return grants
    }

    func add(_ notification: LocalNotification) async {
        added.append(notification)
        if notification.fireDate != nil { pending[notification.id] = notification }
    }

    func pendingIdentifiers() async -> [String] { Array(pending.keys) }

    func removePending(_ ids: [String]) {
        for id in ids { pending[id] = nil }
    }
}
