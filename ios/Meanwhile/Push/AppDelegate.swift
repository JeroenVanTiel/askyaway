import UIKit
import UserNotifications

/// Receives remote notifications (push-payload.v1 data messages) and notification taps.
/// Remote registration starts once the FCM SDK and the owner's Firebase project are added (blocked
/// in S11); until then local moments and reminders work and pushes simply never arrive.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    @MainActor weak var model: AppModel?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                                 fetchCompletionHandler completionHandler: @escaping @Sendable (UIBackgroundFetchResult) -> Void) {
        // Keep only string pairs (the payload is a string map); PushPayload rejects anything else.
        var strings: [String: String] = [:]
        var nonString: [String] = []
        for (key, value) in userInfo {
            guard let key = key as? String else { continue }
            if let value = value as? String { strings[key] = value } else { nonString.append(key) }
        }
        let sendable = strings
        let extraKeys = nonString
        Task { @MainActor in
            var info: [AnyHashable: Any] = sendable
            for key in extraKeys { info[key] = 0 } // non-string values: transport keys are ignored, others rejected
            let handled = await self.model?.handlePush(userInfo: info) ?? false
            completionHandler(handled ? .newData : .noData)
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        guard let placeId = (info["placeId"] as? String).flatMap(UUID.init(uuidString:)) else { return }
        let momentId = info["momentId"] as? String
        await MainActor.run { model?.open(placeId: placeId, momentId: momentId) }
    }
}
