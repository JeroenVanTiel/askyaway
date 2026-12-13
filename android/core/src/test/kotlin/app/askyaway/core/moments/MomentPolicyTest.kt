package app.askyaway.core.moments

import java.time.Instant
import java.time.ZoneId
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlinx.serialization.json.Json

/** T073 port: client rate limits for moments (REQ-MOM-003); severe never gated by tier (REQ-PAY-002). */
class MomentPolicyTest {
    private val policy = MomentPolicy(ZoneId.of("Europe/Amsterdam"))
    private val t0 = Instant.ofEpochSecond(1_796_000_000) // 2026-11-30 01:53 in Amsterdam
    private val notify = MomentDecision.Notify
    private fun suppress(r: SuppressionReason) = MomentDecision.Suppress(r)

    private fun moment(id: String, place: String = "lena", type: String = "first_snow", severity: MomentSeverity = MomentSeverity.NORMAL, at: Instant) =
        MomentCandidate(place, "3094802", id, type, severity, at)

    private fun hours(h: Double): Instant = t0.plusMillis((h * 3_600_000).toLong())

    /** A ledger that is threaded through the calls, like the Swift `inout` one. */
    private class Ledger(val policy: MomentPolicy) {
        var value = MomentLedger()
        fun process(c: MomentCandidate, premium: Boolean, typeEnabled: Boolean = true, now: Instant): MomentDecision {
            val (next, decision) = value.process(c, premium, typeEnabled, now, policy)
            value = next
            return decision
        }
    }

    @Test
    fun firstNormalMomentNotifies() {
        assertEquals(notify, Ledger(policy).process(moment("a", at = t0), true, now = t0))
    }

    @Test
    fun secondNormalMomentForSamePlaceWithin72HoursIsSuppressed() {
        val l = Ledger(policy)
        l.process(moment("a", at = t0), true, now = t0)
        assertEquals(suppress(SuppressionReason.PLACE_COOLDOWN), l.process(moment("b", type = "storm", at = hours(71.0)), true, now = hours(71.0)))
        assertEquals(notify, l.process(moment("c", type = "storm", at = hours(73.0)), true, now = hours(73.0)))
    }

    @Test
    fun cooldownIsPerPlace() {
        val l = Ledger(policy)
        l.process(moment("a", place = "lena", at = t0), true, now = t0)
        assertEquals(notify, l.process(moment("b", place = "mama", at = hours(1.0)), true, now = hours(1.0)))
    }

    @Test
    fun freeTierAllowsOneNormalMomentPerCalendarMonthAcrossPlaces() {
        val l = Ledger(policy)
        assertEquals(notify, l.process(moment("a", place = "lena", at = t0), false, now = t0))
        assertEquals(suppress(SuppressionReason.MONTHLY_QUOTA), l.process(moment("b", place = "mama", at = hours(1.0)), false, now = hours(1.0)))
        val december = Instant.parse("2026-11-30T23:30:00Z") // 2026-12-01 00:30 Amsterdam
        assertEquals(notify, l.process(moment("c", place = "mama", at = december), false, now = december))
    }

    @Test
    fun premiumIsUnlimitedButStillHasThe72HourLimit() {
        val l = Ledger(policy)
        for ((i, place) in listOf("lena", "mama", "opa", "sam").withIndex()) {
            assertEquals(notify, l.process(moment("m$i", place = place, at = hours(i.toDouble())), true, now = hours(i.toDouble())))
        }
        assertEquals(suppress(SuppressionReason.PLACE_COOLDOWN), l.process(moment("again", place = "lena", at = hours(10.0)), true, now = hours(10.0)))
    }

    @Test
    fun severeDeliversOnFreeTierWithQuotaExhausted() {
        val l = Ledger(policy)
        l.process(moment("a", at = t0), false, now = t0)
        assertEquals(suppress(SuppressionReason.MONTHLY_QUOTA), l.process(moment("b", place = "mama", at = hours(1.0)), false, now = hours(1.0)))
        assertEquals(notify, l.process(moment("q", type = "earthquake", severity = MomentSeverity.SEVERE, at = hours(2.0)), false, now = hours(2.0)))
        assertEquals(
            notify, l.process(moment("s", type = "storm", severity = MomentSeverity.SEVERE, at = hours(3.0)), false, now = hours(3.0)),
            "severe is also exempt from the 72 h place limit",
        )
    }

    @Test
    fun severeMomentsDoNotUseTheNormalQuota() {
        val l = Ledger(policy)
        l.process(moment("q", type = "earthquake", severity = MomentSeverity.SEVERE, at = t0), false, now = t0)
        assertEquals(notify, l.process(moment("a", at = hours(1.0)), false, now = hours(1.0)))
    }

    @Test
    fun typeToggleOffSuppressesEvenSevereButTierNeverDoes() {
        val l = Ledger(policy)
        assertEquals(
            suppress(SuppressionReason.TYPE_DISABLED),
            l.process(moment("q", type = "earthquake", severity = MomentSeverity.SEVERE, at = t0), true, typeEnabled = false, now = t0),
        )
        assertEquals(notify, policy.decide(moment("q2", type = "earthquake", severity = MomentSeverity.SEVERE, at = t0), false, true, emptyList(), t0))
    }

    @Test
    fun sameMomentIsProcessedOnce() {
        val l = Ledger(policy)
        l.process(moment("a", at = t0), true, now = t0)
        assertEquals(suppress(SuppressionReason.DUPLICATE), l.process(moment("a", at = t0), true, now = hours(1.0)))
        assertEquals(1, l.value.records.size)
    }

    @Test
    fun suppressedMomentsAreKeptForTheirDay() {
        val l = Ledger(policy)
        l.process(moment("a", at = t0), false, now = t0)
        l.process(moment("b", type = "storm", at = hours(5.0)), false, now = hours(5.0))
        l.process(moment("c", place = "mama", at = hours(6.0)), false, now = hours(6.0))
        val lena = l.value.suppressed("lena", t0.minusSeconds(7 * 86400))
        assertEquals(listOf("b"), lena.map { it.momentId })
        assertEquals("storm", lena.first().type)
        assertEquals(listOf("c"), l.value.suppressed("mama", Instant.EPOCH).map { it.momentId })
    }

    @Test
    fun ledgerRoundTripsAndPrunesOldRecords() {
        val l = Ledger(policy)
        l.process(moment("old", at = t0), true, now = t0)
        l.process(moment("new", place = "mama", at = hours(24.0 * 50)), true, now = hours(24.0 * 50))
        val pruned = l.value.pruned(hours(24.0 * 50))
        assertEquals(listOf("new"), pruned.records.map { it.momentId })
        assertEquals(pruned, Json.decodeFromString(MomentLedger.serializer(), Json.encodeToString(MomentLedger.serializer(), pruned)))
    }
}
