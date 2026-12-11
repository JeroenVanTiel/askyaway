import Foundation

/// Notification permission is asked only when the first moment or important-day reminder is ready
/// to deliver, never during onboarding (REQ-MOM-004). Everything that posts a notification goes
/// through `ensureAuthorized()`; nothing else may call `requestAuthorization()`.
@MainActor
final class PermissionCoordinator {
    private let center: NotificationCenterClient

    init(center: NotificationCenterClient) {
        self.center = center
    }

    /// The current answer without prompting (Settings shows "Notifications are off" when denied).
    func status() async -> NotificationAuthorization {
        await center.authorizationStatus()
    }

    /// Call with a notification in hand. Prompts once (when undetermined); afterwards follows the
    /// user's answer.
    func ensureAuthorized() async -> Bool {
        switch await center.authorizationStatus() {
        case .authorized: return true
        case .denied: return false
        case .notDetermined: return await center.requestAuthorization()
        }
    }
}
