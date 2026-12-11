import Foundation

/// The local reminder 2 days before a free trial ends (spec §6.5 trial_terms). One pending request,
/// replaced on every entitlement refresh and removed once the trial is over or will not renew.
@MainActor
struct TrialReminder {
    static let id = "trial.ends_soon"
    /// The copy says "in 2 days".
    static let lead: TimeInterval = 2 * 24 * 60 * 60

    let notifications: NotificationCenterClient

    /// - Parameters:
    ///   - trialEnd: when the running trial ends; nil when there is no trial that will renew.
    ///   - price: the renewal price as the store shows it; nil skips the reminder rather than guess.
    func update(trialEnd: Date?, price: String?, now: Date) async {
        notifications.removePending([Self.id])
        guard let trialEnd, let price,
              let body = Copy.optional(Copy.Keys.trialEndsSoon, ["price": price]) else { return }
        let fireDate = trialEnd.addingTimeInterval(-Self.lead)
        guard fireDate > now else { return }
        // No title: the system shows the app name above the body.
        await notifications.add(LocalNotification(id: Self.id, title: "", body: body, fireDate: fireDate, userInfo: [:]))
    }
}
