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

    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any]) async
        -> UIBackgroundFetchResult {
        let handled = await model?.handlePush(userInfo: userInfo) ?? false
        return handled ? .newData : .noData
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
