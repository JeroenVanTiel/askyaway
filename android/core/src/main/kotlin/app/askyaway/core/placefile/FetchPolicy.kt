// Freshness rules (REQ-SKY-004). Port of the Swift FetchPolicy.
package app.askyaway.core.placefile

import java.time.Duration
import java.time.Instant

sealed interface FetchTrigger {
    /** Timer, launch or widget refresh: refetch only when the cache is old. */
    data object Scheduled : FetchTrigger

    /** App returned to the foreground: always refetch. */
    data object Foreground : FetchTrigger

    /** A push arrived for this city id: refetch that city. */
    data class Push(val cityId: String) : FetchTrigger
}

data class FetchPolicy(
    /** Refetch when the cached copy was fetched more than this long ago (3 h). */
    val maxCacheAge: Duration = Duration.ofHours(3),
    /** Show the "stale" label when generated_at is more than this long ago (12 h). */
    val staleAfter: Duration = Duration.ofHours(12),
) {
    fun shouldRefetch(cityId: String, fetchedAt: Instant?, now: Instant, trigger: FetchTrigger): Boolean {
        if (fetchedAt == null) return true
        return when {
            trigger == FetchTrigger.Foreground -> true
            trigger is FetchTrigger.Push && trigger.cityId == cityId -> true
            else -> Duration.between(fetchedAt, now) > maxCacheAge
        }
    }

    fun isStale(generatedAt: Instant, now: Instant): Boolean = Duration.between(generatedAt, now) > staleAfter
}
