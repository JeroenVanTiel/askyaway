// Free trial (spec §6.5 trial_terms): the reminder 2 days before the trial ends, which trials count,
// and the trial length the paywall shows.
import StoreKit
import XCTest
@testable import SkyAway
import SkyAwayKit

@MainActor
final class TrialReminderTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let day: TimeInterval = 24 * 60 * 60

    func testSchedulesTwoDaysBeforeTheTrialEndsWithThePrice() async {
        let center = InMemoryNotificationCenter(status: .authorized)
        await TrialReminder(notifications: center).update(trialEnd: now + 14 * day, price: "€9.99", now: now)
        let reminder = center.pending[TrialReminder.id]
        XCTAssertEqual(reminder?.fireDate, now + 12 * day)
        XCTAssertEqual(reminder?.body, L10n.string("trial.ends_soon", ["price": "€9.99"]))
        XCTAssertTrue(reminder?.body.contains("€9.99") ?? false)
    }

    func testRemovesTheReminderWhenThereIsNoRenewingTrial() async {
        let center = InMemoryNotificationCenter(status: .authorized)
        let reminder = TrialReminder(notifications: center)
        await reminder.update(trialEnd: now + 14 * day, price: "€9.99", now: now)
        await reminder.update(trialEnd: nil, price: nil, now: now)
        XCTAssertNil(center.pending[TrialReminder.id])
    }

    func testNoReminderWhenLessThanTwoDaysAreLeftOrThePriceIsUnknown() async {
        let center = InMemoryNotificationCenter(status: .authorized)
        let reminder = TrialReminder(notifications: center)
        await reminder.update(trialEnd: now + day, price: "€9.99", now: now)
        await reminder.update(trialEnd: now + 14 * day, price: nil, now: now)
        XCTAssertTrue(center.added.isEmpty)
    }

    func testOnlyARunningTrialThatWillRenewCounts() {
        let trial = Entitlement(productID: "askyaway.premium.yearly", ownership: .purchased,
                                revocationDate: nil, expirationDate: now + 5 * day, introductoryOffer: true)
        XCTAssertEqual(Entitlement.renewingTrial([trial], now: now), trial)

        var cancelled = trial
        cancelled.willAutoRenew = false
        var paid = trial
        paid.introductoryOffer = false
        var ended = trial
        ended.expirationDate = now - day
        var refunded = trial
        refunded.revocationDate = now
        for e in [cancelled, paid, ended, refunded] {
            XCTAssertNil(Entitlement.renewingTrial([e], now: now))
        }
    }

    func testTrialLengthInDays() {
        XCTAssertEqual(PaywallScreen.trialDays(unit: .week, value: 2, periods: 1), 14)
        XCTAssertEqual(PaywallScreen.trialDays(unit: .day, value: 14, periods: 1), 14)
        XCTAssertNil(PaywallScreen.trialDays(unit: .month, value: 1, periods: 1))
    }
}
