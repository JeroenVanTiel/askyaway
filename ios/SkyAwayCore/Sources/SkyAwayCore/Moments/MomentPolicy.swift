// Client-side moment rate limits (REQ-MOM-003). Severe moments are never gated by tier (REQ-PAY-002).
import Foundation

public enum MomentSeverity: String, Codable, Equatable, Sendable {
    case normal, severe
}

/// A moment for one of the user's places, from a push (push-payload.v1) or a place file.
public struct MomentCandidate: Equatable, Sendable {
    /// The user's place (a person); the 72 h limit is per place.
    public var placeId: String
    public var cityId: String
    public var momentId: String
    /// first_snow, heat_wave, cold_snap, storm, earthquake, hazard_alert, holiday_tomorrow.
    public var type: String
    public var severity: MomentSeverity
    public var at: Date

    public init(placeId: String, cityId: String, momentId: String, type: String, severity: MomentSeverity, at: Date) {
        self.placeId = placeId
        self.cityId = cityId
        self.momentId = momentId
        self.type = type
        self.severity = severity
        self.at = at
    }
}

public enum SuppressionReason: String, Codable, Equatable, Sendable {
    /// A non-severe moment was already notified for this place in the last 72 hours.
    case placeCooldown
    /// Free tier: a non-severe moment was already notified this calendar month (any place).
    case monthlyQuota
    /// The user turned this moment type off in settings.
    case typeDisabled
    /// Already processed (the same moment arrives by push and in the place file).
    case duplicate
}

public enum MomentDecision: Equatable, Sendable {
    case notify
    case suppress(SuppressionReason)
}

/// One processed moment: notified, or suppressed and shown only as a line in Their day.
public struct MomentRecord: Codable, Equatable, Sendable {
    public var placeId: String
    public var cityId: String
    public var momentId: String
    public var type: String
    public var severity: MomentSeverity
    public var at: Date
    public var processedAt: Date
    /// nil when a notification was shown.
    public var suppressed: SuppressionReason?

    public var notified: Bool { suppressed == nil }
}

public struct MomentPolicy: Sendable {
    public static let placeCooldown: TimeInterval = 72 * 3600
    public static let freeNormalPerMonth = 1

    /// Calendar months are counted in the user's home time zone.
    public var calendar: Calendar

    public init(homeTimeZone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = homeTimeZone
        self.calendar = calendar
    }

    /// The decision for one candidate given what was already processed. Tier is consulted only for
    /// normal moments: a severe moment is notified on every tier unless its type is switched off.
    public func decide(_ candidate: MomentCandidate, premium: Bool, typeEnabled: Bool,
                       history: [MomentRecord], now: Date) -> MomentDecision {
        if history.contains(where: { $0.momentId == candidate.momentId && $0.placeId == candidate.placeId }) {
            return .suppress(.duplicate)
        }
        guard typeEnabled else { return .suppress(.typeDisabled) }
        if candidate.severity == .severe { return .notify }

        let notifiedNormal = history.filter { $0.notified && $0.severity == .normal }
        if notifiedNormal.contains(where: {
            $0.placeId == candidate.placeId && now.timeIntervalSince($0.processedAt) < Self.placeCooldown
        }) {
            return .suppress(.placeCooldown)
        }
        if !premium {
            let thisMonth = notifiedNormal.filter { calendar.isDate($0.processedAt, equalTo: now, toGranularity: .month) }
            if thisMonth.count >= Self.freeNormalPerMonth { return .suppress(.monthlyQuota) }
        }
        return .notify
    }
}

/// What the client has notified or suppressed, persisted by the app between launches.
public struct MomentLedger: Codable, Equatable, Sendable {
    /// Long enough for the calendar month and the 7 days of moments Their day shows.
    public static let retention: TimeInterval = 40 * 86400

    public private(set) var records: [MomentRecord]

    public init(records: [MomentRecord] = []) {
        self.records = records
    }

    /// Decides and records the candidate (duplicates are not recorded twice).
    public mutating func process(_ candidate: MomentCandidate, premium: Bool, typeEnabled: Bool, now: Date,
                                 policy: MomentPolicy) -> MomentDecision {
        let decision = policy.decide(candidate, premium: premium, typeEnabled: typeEnabled, history: records, now: now)
        guard decision != .suppress(.duplicate) else { return decision }
        let reason: SuppressionReason?
        if case .suppress(let r) = decision { reason = r } else { reason = nil }
        records.append(MomentRecord(placeId: candidate.placeId, cityId: candidate.cityId, momentId: candidate.momentId,
                                    type: candidate.type, severity: candidate.severity, at: candidate.at,
                                    processedAt: now, suppressed: reason))
        return decision
    }

    /// True when this moment was already processed for this place.
    public func contains(momentId: String, placeId: String) -> Bool {
        records.contains { $0.momentId == momentId && $0.placeId == placeId }
    }

    /// Moments for a place that were not notified, oldest first, for the line in Their day.
    public func suppressed(placeId: String, since: Date) -> [MomentRecord] {
        records.filter { $0.placeId == placeId && !$0.notified && $0.at >= since }
    }

    public mutating func prune(now: Date) {
        records.removeAll { now.timeIntervalSince($0.processedAt) > Self.retention }
    }

    /// Forget a deleted place.
    public mutating func remove(placeId: String) {
        records.removeAll { $0.placeId == placeId }
    }
}
