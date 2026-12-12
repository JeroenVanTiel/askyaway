import Foundation

/// Notification permission is asked only when the first moment or important-day reminder is ready
/// to deliver, never during onboarding (REQ-MOM-004). Everything that posts a notification goes
/// through `ensureAuthorized()`; nothing else may call `requestAuthorization()`.
@MainActor
final class PermissionCoordinator {
    private let center: NotificationCenterClient
    /// Called whenever permission turns out granted: registers for remote notifications (S11).
    var onAuthorized: (@MainActor () -> Void)?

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
        let granted: Bool
        switch await center.authorizationStatus() {
        case .authorized: granted = true
        case .denied: granted = false
        case .notDetermined: granted = await center.requestAuthorization()
        }
        if granted { onAuthorized?() }
        return granted
    }
}
