import UIKit
import UserNotifications
import os
import FirebaseCore
import FirebaseMessaging

/// Firebase (FirebaseMessaging only, no Analytics) runs in real launches. It stays off when the app
/// hosts unit tests or is launched by a UI test or recording, so the suites stay offline and
/// deterministic.
enum PushSetup {
    static var isEnabled: Bool {
        #if DEBUG || PERF_SEED
        return !DebugLaunch.hostsUnitTests && !DebugLaunch.drivenByTests
        #else
        return true
        #endif
    }
}

/// Registers for remote notifications once notification permission is granted (asked only when the
/// first moment or reminder is ready, REQ-MOM-004), at most once per launch.
@MainActor
enum PushRegistration {
    private static var requested = false

    static func register() {
        guard PushSetup.isEnabled, !requested else { return }
        requested = true
        UIApplication.shared.registerForRemoteNotifications()
    }
}

/// Receives remote notifications (push-payload.v1 data messages) and notification taps, and wires
/// FCM (S11): Firebase is configured at launch, the APNs token is handed to Messaging by hand
/// (FirebaseAppDelegateProxyEnabled is NO), and topics are synced again once the FCM registration
/// token exists, since topic calls can fail before it.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, MessagingDelegate {
    private let log = Logger(subsystem: "app.askyaway.ios", category: "push")
    /// The FCM registration token arrived before the model was attached.
    @MainActor private var tokenReady = false
    @MainActor weak var model: AppModel? {
        didSet { if tokenReady, let model { Task { await model.pushTokenDidArrive() } } }
    }

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        if PushSetup.isEnabled {
            FirebaseApp.configure()
            Messaging.messaging().delegate = self
            // Already allowed on an earlier launch: register now (the token can change).
            Task { @MainActor in
                let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                if status == .authorized || status == .provisional || status == .ephemeral { PushRegistration.register() }
            }
        }
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        log.info("APNs token received (\(deviceToken.count, privacy: .public) bytes)")
        Messaging.messaging().apnsToken = deviceToken
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        log.error("remote notification registration failed: \(error.localizedDescription, privacy: .public)")
    }

    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard fcmToken != nil else { return }
        log.info("FCM registration token received")
        Task { @MainActor in await self.registrationTokenArrived() }
    }

    /// Topic subscribes made before the token failed and were not recorded: sync them again.
    @MainActor
    func registrationTokenArrived() async {
        tokenReady = true
        await model?.pushTokenDidArrive()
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
