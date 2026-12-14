// Moments found in refreshed place files (a push may have been missed, or there is no push at all).
// Port of the Swift MomentCenter.processPlaceFiles filter and MomentCenter.text.
package app.askyaway.core.moments

import app.askyaway.core.push.PushPayload
import app.askyaway.core.placefile.PlaceFile
import app.askyaway.core.places.Place
import app.askyaway.core.sky.parseISO8601Millis
import java.time.Duration
import java.time.Instant
import java.time.ZoneId

object PlaceFileMoments {
    /** Moments older than this are not notified (Their day shows the last 7 days). */
    val MAX_AGE: Duration = Duration.ofDays(7)

    /**
     * One candidate per place and moment, oldest first: only moments after the place was added and
     * within the last 7 days, with a known severity.
     */
    fun candidates(places: List<Place>, files: Map<String, PlaceFile>, now: Instant): List<MomentCandidate> =
        places.flatMap { place ->
            val created = parseISO8601Millis(place.createdAt)?.let { Instant.ofEpochMilli(it.toLong()) } ?: Instant.EPOCH
            files[place.city.id]?.moments.orEmpty().mapNotNull { m ->
                val at = parseISO8601Millis(m.at)?.let { Instant.ofEpochMilli(it.toLong()) } ?: return@mapNotNull null
                val severity = MomentSeverity.fromWire(m.severity) ?: return@mapNotNull null
                if (at < created || Duration.between(at, now) > MAX_AGE) return@mapNotNull null
                MomentCandidate(place.id, place.city.id, m.id, m.type, severity, at)
            }
        }.sortedBy { it.at }

    /**
     * A push (push-payload.v1) for every place in that city (port of MomentCenter.process(push:)). The
     * time comes from the refreshed place file when it lists the moment, else now.
     */
    fun pushCandidates(push: PushPayload, places: List<Place>, file: PlaceFile?, now: Instant): List<MomentCandidate> {
        val at = file?.moments?.firstOrNull { it.id == push.momentId }
            ?.let { parseISO8601Millis(it.at) }?.let { Instant.ofEpochMilli(it.toLong()) } ?: now
        return places.filter { it.city.id == push.cityId }
            .map { MomentCandidate(it.id, push.cityId, push.momentId, push.type, push.severity, at) }
    }

    /**
     * Runs every candidate through the policy, oldest first, and returns the updated (pruned) ledger
     * with the candidates that may notify. Android has no billing yet, so callers pass the free tier.
     */
    fun process(
        ledger: MomentLedger, candidates: List<MomentCandidate>, notifies: (String) -> Boolean, premium: Boolean,
        policy: MomentPolicy, now: Instant,
    ): Pair<MomentLedger, List<MomentCandidate>> {
        var next = ledger
        val ready = mutableListOf<MomentCandidate>()
        for (candidate in candidates.sortedBy { it.at }) {
            val (updated, decision) = next.process(candidate, premium, notifies(candidate.type), now, policy)
            next = updated
            if (decision == MomentDecision.Notify) ready += candidate
        }
        return next.pruned(now) to ready
    }

    /** Moments for a place that did not notify in the last 7 days, newest first, for Their day. */
    fun quiet(ledger: MomentLedger, placeId: String, now: Instant): List<MomentRecord> =
        ledger.suppressed(placeId, now.minus(MAX_AGE)).filter { it.suppressed != SuppressionReason.DUPLICATE }.reversed()

    /**
     * The notification text for a candidate; for holiday_tomorrow the holiday's name comes from the
     * place file's day the moment after [MomentCandidate.at], in the city's zone.
     */
    fun text(candidate: MomentCandidate, place: Place, file: PlaceFile?, lookup: (String, Map<String, String>) -> String?): MomentText? {
        var holiday: String? = null
        if (candidate.type == "holiday_tomorrow" && file != null) {
            val tomorrow = candidate.at.atZone(ZoneId.of(place.city.tz)).toLocalDate().plusDays(1).toString()
            file.days.firstOrNull { it.date == tomorrow }?.let { day ->
                holiday = lookup(day.nameKey, emptyMap()) ?: day.nameLocal ?: day.nameEn
            }
        }
        return MomentText.make(candidate.type, place.name, place.city.name, holiday, lookup)
    }
}
