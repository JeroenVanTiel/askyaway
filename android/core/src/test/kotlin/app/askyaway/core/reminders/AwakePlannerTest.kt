package app.askyaway.core.reminders

import app.askyaway.core.day.WakingHours
import java.time.Instant
import java.time.ZoneId
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/** Port of the Swift AwakePlannerTests (REQ-DAY-006). */
class AwakePlannerTest {
    private val amsterdam = ZoneId.of("Europe/Amsterdam")
    private val cebu = ZoneId.of("Asia/Manila")
    private val newYork = ZoneId.of("America/New_York")
    private fun t(iso: String) = Instant.parse(iso)
    private fun homeClock(at: Instant, zone: ZoneId) = at.atZone(zone).let { "%02d-%02d %02d:%02d".format(it.monthValue, it.dayOfMonth, it.hour, it.minute) }

    @Test
    fun oneReminderPerDayAtTheCallWindowStartAcrossSpringForward() {
        // Cebu wakes at 00:00 Amsterdam time, so the window opens when home wakes at 07:00.
        val plan = AwakePlanner.plan("mama", t("2027-03-26T12:00:00Z"), amsterdam, WakingHours.STANDARD, cebu, WakingHours.STANDARD)
        assertEquals(listOf(t("2027-03-27T06:00:00Z"), t("2027-03-28T05:00:00Z"), t("2027-03-29T05:00:00Z")), plan.take(3).map { it.fireAt })
        assertEquals(AwakePlanner.DAYS, plan.size, "one per day for the planning horizon; today's window already opened")
        assertEquals(plan.size, plan.map { it.homeDate }.toSet().size, "at most one per place per day")
        assertTrue(plan.all { homeClock(it.fireAt, amsterdam).endsWith("07:00") })
        assertEquals("awake.mama.2027-03-27", plan.first().id)
    }

    @Test
    fun fallBackKeepsSevenOClockHomeTime() {
        val plan = AwakePlanner.plan("mama", t("2027-10-29T12:00:00Z"), amsterdam, WakingHours.STANDARD, cebu, WakingHours.STANDARD)
        assertEquals(listOf(t("2027-10-30T05:00:00Z"), t("2027-10-31T06:00:00Z"), t("2027-11-01T06:00:00Z")), plan.take(3).map { it.fireAt })
    }

    @Test
    fun placeWakingDecidesTheTimeAndFollowsBothChangeDates() {
        // New York wakes at 13:00 Amsterdam time, 12:00 between the US (14 Mar) and EU (28 Mar) changes.
        val plan = AwakePlanner.plan("lena", t("2027-03-12T00:00:00Z"), amsterdam, WakingHours.STANDARD, newYork, WakingHours.STANDARD, days = 20)
        val byDate = plan.associate { it.homeDate to homeClock(it.fireAt, amsterdam) }
        assertEquals("03-13 13:00", byDate["2027-03-13"])
        assertEquals("03-15 12:00", byDate["2027-03-15"])
        assertEquals("03-27 12:00", byDate["2027-03-27"])
        assertEquals("03-29 13:00", byDate["2027-03-29"])
    }

    @Test
    fun neverInsideTheHomeSleepingHours() {
        val zones = listOf("Asia/Manila", "America/New_York", "Australia/Sydney", "America/Los_Angeles", "Asia/Kolkata",
            "Pacific/Auckland", "America/Paramaribo").map(ZoneId::of)
        val homes = listOf(WakingHours.STANDARD, WakingHours(9 * 60, 17 * 60), WakingHours(10 * 60, 2 * 60))
        val places = listOf(WakingHours.STANDARD, WakingHours(22 * 60, 2 * 60), WakingHours(5 * 60, 21 * 60))
        for (now in listOf(t("2027-03-25T09:00:00Z"), t("2027-10-28T09:00:00Z"))) {
            for (zone in zones) for (home in homes) for (place in places) {
                val plan = AwakePlanner.plan("p", now, amsterdam, home, zone, place)
                assertEquals(plan.size, plan.map { it.homeDate }.toSet().size, "$zone duplicate day")
                for (r in plan) {
                    assertTrue(r.fireAt > now)
                    val local = r.fireAt.atZone(amsterdam)
                    assertTrue(home.contains(local.hour * 60 + local.minute), "$zone $home $place: ${r.fireAt} is in the home sleeping hours")
                }
            }
        }
    }

    @Test
    fun noSharedWakingHoursMeansNoReminder() {
        val plan = AwakePlanner.plan("p", t("2027-06-01T00:00:00Z"), amsterdam, WakingHours(480, 960),
            ZoneId.of("Pacific/Auckland"), WakingHours(480, 960))
        assertEquals(emptyList(), plan)
    }
}
