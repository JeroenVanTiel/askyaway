// Client-side moment rate limits (REQ-MOM-003). Severe moments are never gated by tier (REQ-PAY-002).
// Port of the Swift MomentPolicy and MomentLedger.
package app.askyaway.core.moments

import java.time.Duration
import java.time.Instant
import java.time.YearMonth
import java.time.ZoneId
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable
enum class MomentSeverity {
    @SerialName("normal") NORMAL,
    @SerialName("severe") SEVERE;

    val wire: String get() = name.lowercase()

    companion object {
        fun fromWire(value: String): MomentSeverity? = entries.firstOrNull { it.wire == value }
    }
}

/** A moment for one of the user's places, from a push (push-payload.v1) or a place file. */
data class MomentCandidate(
    /** The user's place (a person); the 72 h limit is per place. */
    val placeId: String,
    val cityId: String,
    val momentId: String,
    /** first_snow, heat_wave, cold_snap, storm, earthquake, hazard_alert, holiday_tomorrow. */
    val type: String,
    val severity: MomentSeverity,
    val at: Instant,
)

@Serializable
enum class SuppressionReason {
    /** A non-severe moment was already notified for this place in the last 72 hours. */
    @SerialName("placeCooldown") PLACE_COOLDOWN,

    /** Free tier: a non-severe moment was already notified this calendar month (any place). */
    @SerialName("monthlyQuota") MONTHLY_QUOTA,

    /** The user turned this moment type off in settings. */
    @SerialName("typeDisabled") TYPE_DISABLED,

    /** Already processed (the same moment arrives by push and in the place file). */
    @SerialName("duplicate") DUPLICATE,
}

sealed interface MomentDecision {
    data object Notify : MomentDecision
    data class Suppress(val reason: SuppressionReason) : MomentDecision
}

/** One processed moment: notified, or suppressed and shown only as a line in Their day. Times are epoch ms. */
@Serializable
data class MomentRecord(
    val placeId: String,
    val cityId: String,
    val momentId: String,
    val type: String,
    val severity: MomentSeverity,
    val atMs: Long,
    val processedAtMs: Long,
    /** Null when a notification was shown. */
    val suppressed: SuppressionReason? = null,
) {
    val notified: Boolean get() = suppressed == null
    val at: Instant get() = Instant.ofEpochMilli(atMs)
    val processedAt: Instant get() = Instant.ofEpochMilli(processedAtMs)
}

/** Calendar months are counted in the user's home time zone. */
class MomentPolicy(private val homeZone: ZoneId) {
    /**
     * The decision for one candidate given what was already processed. Tier is consulted only for
     * normal moments: a severe moment is notified on every tier unless its type is switched off.
     */
    fun decide(candidate: MomentCandidate, premium: Boolean, typeEnabled: Boolean, history: List<MomentRecord>, now: Instant): MomentDecision {
        if (history.any { it.momentId == candidate.momentId && it.placeId == candidate.placeId }) {
            return MomentDecision.Suppress(SuppressionReason.DUPLICATE)
        }
        if (!typeEnabled) return MomentDecision.Suppress(SuppressionReason.TYPE_DISABLED)
        if (candidate.severity == MomentSeverity.SEVERE) return MomentDecision.Notify

        val notifiedNormal = history.filter { it.notified && it.severity == MomentSeverity.NORMAL }
        if (notifiedNormal.any { it.placeId == candidate.placeId && Duration.between(it.processedAt, now) < PLACE_COOLDOWN }) {
            return MomentDecision.Suppress(SuppressionReason.PLACE_COOLDOWN)
        }
        if (!premium) {
            val month = YearMonth.from(now.atZone(homeZone))
            val thisMonth = notifiedNormal.count { YearMonth.from(it.processedAt.atZone(homeZone)) == month }
            if (thisMonth >= FREE_NORMAL_PER_MONTH) return MomentDecision.Suppress(SuppressionReason.MONTHLY_QUOTA)
        }
        return MomentDecision.Notify
    }

    companion object {
        val PLACE_COOLDOWN: Duration = Duration.ofHours(72)
        const val FREE_NORMAL_PER_MONTH = 1
    }
}

/** What the client has notified or suppressed, persisted by the app between launches. */
@Serializable
data class MomentLedger(val records: List<MomentRecord> = emptyList()) {
    /** Decides and records the candidate (duplicates are not recorded twice). */
    fun process(candidate: MomentCandidate, premium: Boolean, typeEnabled: Boolean, now: Instant, policy: MomentPolicy): Pair<MomentLedger, MomentDecision> {
        val decision = policy.decide(candidate, premium, typeEnabled, records, now)
        if (decision == MomentDecision.Suppress(SuppressionReason.DUPLICATE)) return this to decision
        val reason = (decision as? MomentDecision.Suppress)?.reason
        val record = MomentRecord(
            candidate.placeId, candidate.cityId, candidate.momentId, candidate.type, candidate.severity,
            candidate.at.toEpochMilli(), now.toEpochMilli(), reason,
        )
        return copy(records = records + record) to decision
    }

    /** True when this moment was already processed for this place. */
    fun contains(momentId: String, placeId: String): Boolean = records.any { it.momentId == momentId && it.placeId == placeId }

    /** Moments for a place that were not notified, oldest first, for the line in Their day. */
    fun suppressed(placeId: String, since: Instant): List<MomentRecord> =
        records.filter { it.placeId == placeId && !it.notified && it.at >= since }

    fun pruned(now: Instant): MomentLedger = copy(records = records.filter { Duration.between(it.processedAt, now) <= RETENTION })

    /** Forget a deleted place. */
    fun removing(placeId: String): MomentLedger = copy(records = records.filter { it.placeId != placeId })

    companion object {
        /** Long enough for the calendar month and the 7 days of moments Their day shows. */
        val RETENTION: Duration = Duration.ofDays(40)
    }
}
