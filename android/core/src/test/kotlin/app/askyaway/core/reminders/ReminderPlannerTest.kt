package app.askyaway.core.reminders

import app.askyaway.core.placefile.PlaceFile
import java.time.Instant
import java.time.ZoneId
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/** T076 port: important-day reminders 3 days before and on the day, 09:00 home time (REQ-DAY-005). */
class ReminderPlannerTest {
    private val amsterdam = ZoneId.of("Europe/Amsterdam")
    private fun at(iso: String) = Instant.parse(iso)
    private fun fixture(name: String) = PlaceFile.decode(javaClass.getResource("/place-files/$name.json")!!.readText())

    @Test
    fun schedulesThreeDaysBeforeAndOnTheDayAtNineHomeTime() {
        val reminders = ReminderPlanner.plan("lena", fixture("krakow").days, amsterdam, at("2026-11-29T15:00:00Z"))
        assertEquals(listOf(at("2026-12-03T08:00:00Z"), at("2026-12-06T08:00:00Z")), reminders.map { it.fireAt })
        assertEquals(listOf(3, 0), reminders.map { it.daysBefore })
        assertEquals(setOf("day.saint_nicholas"), reminders.map { it.nameKey }.toSet())
    }

    @Test
    fun nineIsInTheHomeTimeZoneNotThePlaces() {
        val reminders = ReminderPlanner.plan("opa", fixture("tromso-polar-night").days, ZoneId.of("Asia/Manila"), at("2026-11-29T15:00:00Z"))
        assertEquals(listOf(at("2026-12-21T01:00:00Z"), at("2026-12-24T01:00:00Z")), reminders.map { it.fireAt })
    }

    @Test
    fun publicHolidaysAndPastTimesAreSkipped() {
        assertTrue(ReminderPlanner.plan("mama", fixture("cebu").days, amsterdam, at("2026-11-29T15:00:00Z")).isEmpty())
        assertEquals(listOf(0), ReminderPlanner.plan("lena", fixture("krakow").days, amsterdam, at("2026-12-04T10:00:00Z")).map { it.daysBefore })
    }

    @Test
    fun identifiersAreStableSoARefreshReplacesThem() {
        val days = fixture("krakow").days
        val a = ReminderPlanner.plan("lena", days, amsterdam, at("2026-11-29T15:00:00Z"))
        val b = ReminderPlanner.plan("lena", days, amsterdam, at("2026-11-30T15:00:00Z"))
        assertEquals(a.map { it.id }, b.map { it.id })
        assertEquals(listOf("reminder.lena.2026-12-06.3", "reminder.lena.2026-12-06.0"), a.map { it.id })
        assertTrue(a.all { it.id.startsWith(ReminderPlanner.identifierPrefix("lena")) })
    }
}
