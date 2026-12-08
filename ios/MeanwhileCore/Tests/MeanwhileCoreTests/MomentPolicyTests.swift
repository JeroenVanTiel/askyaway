// T073: client rate limits for moments (REQ-MOM-003) and severe moments never gated by tier
// (REQ-PAY-002).
import XCTest
@testable import MeanwhileCore

final class MomentPolicyTests: XCTestCase {
    private let amsterdam = TimeZone(identifier: "Europe/Amsterdam")!
    private var policy: MomentPolicy { MomentPolicy(homeTimeZone: amsterdam) }
    private let t0 = Date(timeIntervalSince1970: 1_796_000_000) // 2026-11-30 01:53 in Amsterdam

    private func moment(_ id: String, place: String = "lena", type: String = "first_snow",
                        severity: MomentSeverity = .normal, at: Date) -> MomentCandidate {
        MomentCandidate(placeId: place, cityId: "3094802", momentId: id, type: type, severity: severity, at: at)
    }

    private func hours(_ h: Double) -> Date { t0.addingTimeInterval(h * 3600) }

    func testFirstNormalMomentNotifies() {
        var ledger = MomentLedger()
        XCTAssertEqual(ledger.process(moment("a", at: t0), premium: true, typeEnabled: true, now: t0, policy: policy), .notify)
    }

    func testSecondNormalMomentForSamePlaceWithin72HoursIsSuppressed() {
        var ledger = MomentLedger()
        _ = ledger.process(moment("a", at: t0), premium: true, typeEnabled: true, now: t0, policy: policy)
        let second = moment("b", type: "storm", at: hours(71))
        XCTAssertEqual(ledger.process(second, premium: true, typeEnabled: true, now: hours(71), policy: policy),
                       .suppress(.placeCooldown))
        let third = moment("c", type: "storm", at: hours(73))
        XCTAssertEqual(ledger.process(third, premium: true, typeEnabled: true, now: hours(73), policy: policy), .notify)
    }

    func testCooldownIsPerPlace() {
        var ledger = MomentLedger()
        _ = ledger.process(moment("a", place: "lena", at: t0), premium: true, typeEnabled: true, now: t0, policy: policy)
        XCTAssertEqual(ledger.process(moment("b", place: "mama", at: hours(1)), premium: true, typeEnabled: true,
                                      now: hours(1), policy: policy), .notify)
    }

    func testFreeTierAllowsOneNormalMomentPerCalendarMonthAcrossPlaces() {
        var ledger = MomentLedger()
        XCTAssertEqual(ledger.process(moment("a", place: "lena", at: t0), premium: false, typeEnabled: true,
                                      now: t0, policy: policy), .notify)
        XCTAssertEqual(ledger.process(moment("b", place: "mama", at: hours(1)), premium: false, typeEnabled: true,
                                      now: hours(1), policy: policy), .suppress(.monthlyQuota))
        // A new calendar month in the home time zone resets the quota: 2026-12-01 00:30 Amsterdam.
        let december = ISO8601DateFormatter().date(from: "2026-11-30T23:30:00Z")!
        XCTAssertEqual(ledger.process(moment("c", place: "mama", at: december), premium: false, typeEnabled: true,
                                      now: december, policy: policy), .notify)
    }

    func testPremiumIsUnlimitedButStillHasThe72HourLimit() {
        var ledger = MomentLedger()
        for (i, place) in ["lena", "mama", "opa", "sam"].enumerated() {
            XCTAssertEqual(ledger.process(moment("m\(i)", place: place, at: hours(Double(i))), premium: true,
                                          typeEnabled: true, now: hours(Double(i)), policy: policy), .notify)
        }
        XCTAssertEqual(ledger.process(moment("again", place: "lena", at: hours(10)), premium: true, typeEnabled: true,
                                      now: hours(10), policy: policy), .suppress(.placeCooldown))
    }

    /// REQ-PAY-002: no code path gates severe moments on tier.
    func testSevereDeliversOnFreeTierWithQuotaExhausted() {
        var ledger = MomentLedger()
        _ = ledger.process(moment("a", at: t0), premium: false, typeEnabled: true, now: t0, policy: policy)
        XCTAssertEqual(ledger.process(moment("b", place: "mama", at: hours(1)), premium: false, typeEnabled: true,
                                      now: hours(1), policy: policy), .suppress(.monthlyQuota))
        let quake = moment("q", place: "lena", type: "earthquake", severity: .severe, at: hours(2))
        XCTAssertEqual(ledger.process(quake, premium: false, typeEnabled: true, now: hours(2), policy: policy), .notify)
        let storm = moment("s", place: "lena", type: "storm", severity: .severe, at: hours(3))
        XCTAssertEqual(ledger.process(storm, premium: false, typeEnabled: true, now: hours(3), policy: policy), .notify,
                       "severe is also exempt from the 72 h place limit")
    }

    func testSevereMomentsDoNotUseTheNormalQuota() {
        var ledger = MomentLedger()
        _ = ledger.process(moment("q", type: "earthquake", severity: .severe, at: t0), premium: false, typeEnabled: true,
                           now: t0, policy: policy)
        XCTAssertEqual(ledger.process(moment("a", at: hours(1)), premium: false, typeEnabled: true, now: hours(1),
                                      policy: policy), .notify)
    }

    func testTypeToggleOffSuppressesEvenSevereButTierNeverDoes() {
        var ledger = MomentLedger()
        let quake = moment("q", type: "earthquake", severity: .severe, at: t0)
        XCTAssertEqual(ledger.process(quake, premium: true, typeEnabled: false, now: t0, policy: policy),
                       .suppress(.typeDisabled))
        XCTAssertEqual(policy.decide(moment("q2", type: "earthquake", severity: .severe, at: t0), premium: false,
                                     typeEnabled: true, history: [], now: t0), .notify)
    }

    func testSameMomentIsProcessedOnce() {
        var ledger = MomentLedger()
        _ = ledger.process(moment("a", at: t0), premium: true, typeEnabled: true, now: t0, policy: policy)
        XCTAssertEqual(ledger.process(moment("a", at: t0), premium: true, typeEnabled: true, now: hours(1), policy: policy),
                       .suppress(.duplicate))
        XCTAssertEqual(ledger.records.count, 1)
    }

    func testSuppressedMomentsAreKeptForTheirDay() {
        var ledger = MomentLedger()
        _ = ledger.process(moment("a", at: t0), premium: false, typeEnabled: true, now: t0, policy: policy)
        _ = ledger.process(moment("b", type: "storm", at: hours(5)), premium: false, typeEnabled: true, now: hours(5), policy: policy)
        _ = ledger.process(moment("c", place: "mama", at: hours(6)), premium: false, typeEnabled: true, now: hours(6), policy: policy)
        let lena = ledger.suppressed(placeId: "lena", since: t0.addingTimeInterval(-7 * 86400))
        XCTAssertEqual(lena.map(\.momentId), ["b"])
        XCTAssertEqual(lena.first?.type, "storm")
        XCTAssertEqual(ledger.suppressed(placeId: "mama", since: .distantPast).map(\.momentId), ["c"])
    }

    func testLedgerRoundTripsAndPrunesOldRecords() throws {
        var ledger = MomentLedger()
        _ = ledger.process(moment("old", at: t0), premium: true, typeEnabled: true, now: t0, policy: policy)
        _ = ledger.process(moment("new", place: "mama", at: hours(24 * 50)), premium: true, typeEnabled: true,
                           now: hours(24 * 50), policy: policy)
        ledger.prune(now: hours(24 * 50))
        XCTAssertEqual(ledger.records.map(\.momentId), ["new"])
        let decoded = try JSONDecoder().decode(MomentLedger.self, from: JSONEncoder().encode(ledger))
        XCTAssertEqual(decoded, ledger)
    }
}
