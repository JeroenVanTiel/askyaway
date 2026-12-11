// Freshness rules (REQ-SKY-004).
import Foundation

public enum FetchTrigger: Equatable {
    /// Timer, launch or widget refresh: refetch only when the cache is old.
    case scheduled
    /// App returned to the foreground: always refetch.
    case foreground
    /// A push arrived for this city id: refetch that city.
    case push(cityId: String)
}

public struct FetchPolicy: Equatable {
    /// Refetch when the cached copy was fetched more than this long ago (3 h).
    public var maxCacheAge: TimeInterval = 3 * 3600
    /// Show the "stale" label when generated_at is more than this long ago (12 h).
    public var staleAfter: TimeInterval = 12 * 3600

    public init() {}

    public func shouldRefetch(cityId: String, fetchedAt: Date?, now: Date, trigger: FetchTrigger) -> Bool {
        guard let fetchedAt = fetchedAt else { return true }
        switch trigger {
        case .foreground:
            return true
        case .push(let pushed) where pushed == cityId:
            return true
        case .push, .scheduled:
            return now.timeIntervalSince(fetchedAt) > maxCacheAge
        }
    }

    public func isStale(generatedAt: Date, now: Date) -> Bool {
        now.timeIntervalSince(generatedAt) > staleAfter
    }
}
