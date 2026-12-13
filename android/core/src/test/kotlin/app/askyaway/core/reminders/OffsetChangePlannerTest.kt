package app.askyaway.core.reminders

import java.time.Instant
import java.time.ZoneId
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Port of the Swift OffsetChangeTests (REQ-DAY-007). */
class OffsetChangePlannerTest {
    private val amsterdam = ZoneId.of("Europe/Amsterdam")
    private fun t(iso: String) = Instant.parse(iso)
    private fun zone(id: String) = ZoneId.of(id)
    private val hour = 3600
    private val year2027 = t("2027-01-01T00:00:00Z") to t("2028-01-01T00:00:00Z")

    @Test
    fun cebuHasNoDaylightSavingSoOnlyTheHomeChangesCount() {
        val c = OffsetChangePlanner.changes(amsterdam, zone("Asia/Manila"), year2027.first, year2027.second)
        assertEquals(listOf(t("2027-03-28T01:00:00Z"), t("2027-10-31T01:00:00Z")), c.map { it.at })
        assertEquals(listOf(7 * hour, 6 * hour), c.map { it.oldOffset })
        assertEquals(listOf(6 * hour, 7 * hour), c.map { it.newOffset })
    }

    @Test
    fun newYorkChangesOnOtherDatesSoTheGapMovesFourTimes() {
        val c = OffsetChangePlanner.changes(amsterdam, zone("America/New_York"), year2027.first, year2027.second)
        assertEquals(
            listOf(t("2027-03-14T07:00:00Z"), t("2027-03-28T01:00:00Z"), t("2027-10-31T01:00:00Z"), t("2027-11-07T06:00:00Z")),
            c.map { it.at },
        )
        assertEquals(listOf(-5 * hour, -6 * hour, -5 * hour, -6 * hour), c.map { it.newOffset })
    }

    @Test
    fun sydneyIsInTheOtherHemisphere() {
        val c = OffsetChangePlanner.changes(amsterdam, zone("Australia/Sydney"), year2027.first, year2027.second)
        assertEquals(
            listOf(t("2027-03-28T01:00:00Z"), t("2027-04-03T16:00:00Z"), t("2027-10-02T16:00:00Z"), t("2027-10-31T01:00:00Z")),
            c.map { it.at },
        )
        assertEquals(listOf(10 * hour, 9 * hour, 8 * hour, 9 * hour), c.map { it.oldOffset })
        assertEquals(listOf(9 * hour, 8 * hour, 9 * hour, 10 * hour), c.map { it.newOffset })
    }

    @Test
    fun sameZoneNeverChanges() {
        assertEquals(emptyList(), OffsetChangePlanner.changes(amsterdam, zone("Europe/Berlin"), year2027.first, year2027.second))
    }

    @Test
    fun theirDayLineShowsFromSevenDaysBefore() {
        val cebu = zone("Asia/Manila")
        assertNull(OffsetChangePlanner.upcoming(amsterdam, cebu, t("2027-03-21T00:59:00Z")))
        val line = assertNotNull(OffsetChangePlanner.upcoming(amsterdam, cebu, t("2027-03-21T01:00:00Z")))
        assertEquals(t("2027-03-28T01:00:00Z"), line.at)
        assertEquals(6 * hour, line.newOffset)
        assertNotNull(OffsetChangePlanner.upcoming(amsterdam, cebu, t("2027-03-28T00:59:00Z")))
        assertNull(OffsetChangePlanner.upcoming(amsterdam, cebu, t("2027-03-28T01:00:00Z")))
    }

    @Test
    fun oneNoticeTwoDaysBeforeAtNineHomeTime() {
        val n = OffsetChangePlanner.notices("mama", amsterdam, zone("Asia/Manila"), t("2027-01-01T00:00:00Z"), horizonDays = 365)
        assertEquals(listOf(t("2027-03-26T08:00:00Z"), t("2027-10-29T07:00:00Z")), n.map { it.fireAt })
        assertEquals(listOf("offset.mama.2027-03-28", "offset.mama.2027-10-31"), n.map { it.id })
        assertTrue(n.all { it.id.startsWith(OffsetChangePlanner.identifierPrefix("mama")) })
    }

    @Test
    fun noticeDayIsTheHomeDayOfTheChange() {
        // Sydney's April change happens on Saturday evening in Amsterdam, so the notice is on Thursday.
        val n = OffsetChangePlanner.notices("opa", amsterdam, zone("Australia/Sydney"), t("2027-03-01T00:00:00Z"), horizonDays = 60)
        assertEquals(listOf(t("2027-03-26T08:00:00Z"), t("2027-04-01T07:00:00Z")), n.map { it.fireAt })
        assertEquals(listOf("2027-03-28", "2027-04-03"), n.map { it.homeDate })
    }

    @Test
    fun newYorkNoticesAndPastNoticesAreSkipped() {
        val n = OffsetChangePlanner.notices("lena", amsterdam, zone("America/New_York"), t("2027-03-12T09:00:00Z"), horizonDays = 300)
        // The 14 March notice (12 March 08:00Z) is already past.
        assertEquals(listOf(t("2027-03-26T08:00:00Z"), t("2027-10-29T07:00:00Z"), t("2027-11-05T08:00:00Z")), n.map { it.fireAt })
    }
}
