package app.askyaway.core.day

import app.askyaway.core.sky.parseISO8601Millis
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * Call window (REQ-DAY-002) and call badge (REQ-DAY-003). Port of the Swift CallWindowTests:
 * every case injects `now` and both time zones; nothing reads the device clock or zone.
 */
class CallWindowTest {
    private val amsterdam = ZoneId.of("Europe/Amsterdam")
    private val cebu = ZoneId.of("Asia/Manila")
    private val standard = WakingHours(7 * 60, 23 * 60)

    private fun at(iso: String) = Instant.ofEpochMilli(parseISO8601Millis(iso)!!.toLong())

    /** "HH:mm–HH:mm yyyy-MM-dd" of a span in [zone] (the start date), for readable assertions. */
    private fun wall(span: TimeSpan, zone: ZoneId): String {
        val hm = DateTimeFormatter.ofPattern("HH:mm")
        val s = span.start.atZone(zone)
        return "${hm.format(s)}–${hm.format(span.end.atZone(zone))} ${s.toLocalDate()}"
    }

    private fun window(
        now: String, home: ZoneId = amsterdam, homeHours: WakingHours = standard,
        place: ZoneId = cebu, placeHours: WakingHours = standard,
    ) = CallWindow.compute(at(now), home, homeHours, place, placeHours)

    private fun span(result: CallWindowResult) = assertIs<CallWindowResult.Window>(result, "expected a window, got $result").span

    @Test
    fun amsterdamCebuReference() {
        val w = span(window("2026-11-29T16:40:00+01:00"))
        assertEquals("07:00–16:00 2026-11-30", wall(w, amsterdam))
        assertEquals(at("2026-11-30T07:00:00+01:00"), w.start)
        assertEquals(at("2026-11-30T16:00:00+01:00"), w.end)
    }

    @Test
    fun insideTheWindowStartsNow() {
        assertEquals("10:00–16:00 2026-11-30", wall(span(window("2026-11-30T10:00:00+01:00")), amsterdam))
    }

    @Test
    fun windowIsClippedToTheNext24Hours() {
        assertEquals("07:00–16:00 2026-11-30", wall(span(window("2026-11-30T06:00:00+01:00")), amsterdam))
        assertTrue(span(window("2026-11-29T20:00:00+01:00")).end <= at("2026-11-30T20:00:00+01:00"))
    }

    @Test
    fun noOverlapEverHasNoNextWindow() {
        val morning = WakingHours(7 * 60, 12 * 60)
        assertEquals(CallWindowResult.NoOverlap(null), window("2026-11-29T16:40:00+01:00", homeHours = morning, placeHours = morning))
    }

    @Test
    fun noOverlapTodayReturnsTheNextOverlapAfterADSTShift() {
        val result = window("2027-03-26T12:00:00+01:00", homeHours = WakingHours(7 * 60, 8 * 60), placeHours = WakingHours(13 * 60, 14 * 60))
        val next = assertNotNull(assertIs<CallWindowResult.NoOverlap>(result).next)
        assertEquals("07:00–08:00 2027-03-28", wall(next, amsterdam))
        assertEquals(at("2027-03-28T05:00:00Z"), next.start)
    }

    @Test
    fun springForward20270328() {
        val w = span(window("2027-03-27T20:00:00+01:00"))
        assertEquals("07:00–17:00 2027-03-28", wall(w, amsterdam))
        assertEquals(Duration.ofHours(10), w.duration)
    }

    @Test
    fun fallBack20271031() {
        val w = span(window("2027-10-30T20:00:00+02:00"))
        assertEquals("07:00–16:00 2027-10-31", wall(w, amsterdam))
        assertEquals(Duration.ofHours(9), w.duration)
    }

    @Test
    fun dayBeforeFallBackStillUsesSummerTime() {
        assertEquals("07:00–17:00 2027-10-30", wall(span(window("2027-10-29T20:00:00+02:00")), amsterdam))
    }

    @Test
    fun placeSideDSTWithHomeInCebu() {
        assertEquals("13:00–23:00 2027-03-28", wall(span(window("2027-03-28T08:00:00+08:00", home = cebu, place = amsterdam)), cebu))
    }

    @Test
    fun windowEdgeInsideTheSpringForwardGap() {
        val w = span(
            window(
                "2027-03-28T01:00:00+01:00", home = amsterdam, homeHours = WakingHours(0, 24 * 60),
                place = amsterdam, placeHours = WakingHours(2 * 60 + 30, 10 * 60),
            ),
        )
        assertEquals(at("2027-03-28T03:00:00+02:00"), w.start)
        assertEquals("03:00–10:00 2027-03-28", wall(w, amsterdam))
    }

    @Test
    fun windowCrossingMidnight() {
        assertEquals("16:40–19:00 2026-11-29", wall(span(window("2026-11-29T16:40:00+01:00", placeHours = WakingHours(10 * 60, 2 * 60))), amsterdam))
    }

    private data class BadgeCase(val now: String, val homeHours: WakingHours, val placeHours: WakingHours, val expected: CallBadge, val note: String)

    @Test
    fun badgeTable() {
        val s = standard
        val cases = listOf(
            BadgeCase("2026-11-29T16:40:00+01:00", s, s, CallBadge.LATE, "23:40 Cebu, after 23:00"),
            BadgeCase("2026-11-30T10:00:00+01:00", s, s, CallBadge.GOOD_TIME, "17:00 Cebu, both awake"),
            BadgeCase("2026-11-30T07:00:00+01:00", s, s, CallBadge.GOOD_TIME, "window start is inclusive"),
            BadgeCase("2026-11-30T16:00:00+01:00", s, s, CallBadge.LATE, "window end is exclusive (23:00 Cebu)"),
            BadgeCase("2026-11-29T23:30:00+01:00", s, s, CallBadge.EARLY, "06:30 Cebu, before 07:00"),
            BadgeCase("2026-11-29T19:30:00+01:00", s, s, CallBadge.LATE, "02:30 Cebu, first half of the night"),
            BadgeCase("2026-11-29T21:00:00+01:00", s, s, CallBadge.EARLY, "04:00 Cebu, second half of the night"),
            BadgeCase("2026-11-30T02:00:00+01:00", s, s, CallBadge.NONE, "09:00 Cebu but home is asleep"),
            BadgeCase("2026-11-29T22:00:00+01:00", s, WakingHours(5 * 60, 21 * 60), CallBadge.GOOD_TIME, "05:00 Cebu with a 05:00 start"),
            BadgeCase("2026-11-30T08:00:00+01:00", s, WakingHours(16 * 60, 23 * 60), CallBadge.EARLY, "15:00 Cebu with a 16:00 start"),
            BadgeCase("2026-11-30T08:00:00+01:00", s, WakingHours(7 * 60, 14 * 60), CallBadge.LATE, "15:00 Cebu with a 14:00 end"),
            BadgeCase("2026-11-29T23:30:00+01:00", WakingHours(6 * 60, 24 * 60), WakingHours(6 * 60, 23 * 60), CallBadge.GOOD_TIME, "home to midnight, 06:30 Cebu"),
            BadgeCase("2026-11-30T06:30:00+01:00", WakingHours(6 * 60, 22 * 60), s, CallBadge.GOOD_TIME, "earlier home start"),
            BadgeCase("2026-11-29T18:00:00+01:00", s, WakingHours(10 * 60, 2 * 60), CallBadge.GOOD_TIME, "01:00 Cebu, inside a window that crosses midnight"),
            BadgeCase("2026-11-29T20:00:00+01:00", s, WakingHours(10 * 60, 2 * 60), CallBadge.LATE, "03:00 Cebu, just after 02:00"),
            BadgeCase("2026-11-30T01:00:00+01:00", WakingHours(0, 24 * 60), WakingHours(10 * 60, 2 * 60), CallBadge.EARLY, "08:00 Cebu, before 10:00"),
        )
        for (c in cases) {
            assertEquals(c.expected, CallWindow.badge(at(c.now), amsterdam, c.homeHours, cebu, c.placeHours), "${c.now}: ${c.note}")
        }
    }

    @Test
    fun badgeAcrossDST() {
        assertEquals(CallBadge.GOOD_TIME, CallWindow.badge(at("2027-03-28T07:30:00+02:00"), amsterdam, standard, cebu, standard))
        assertEquals(CallBadge.LATE, CallWindow.badge(at("2027-10-31T16:30:00+01:00"), amsterdam, standard, cebu, standard))
        assertEquals(CallBadge.GOOD_TIME, CallWindow.badge(at("2027-10-30T16:30:00+02:00"), amsterdam, standard, cebu, standard))
    }

    @Test
    fun badgeStringKeys() {
        assertEquals("badge.good_time", CallBadge.GOOD_TIME.stringKey)
        assertEquals("badge.early", CallBadge.EARLY.stringKey)
        assertEquals("badge.late", CallBadge.LATE.stringKey)
        assertNull(CallBadge.NONE.stringKey)
    }

    @Test
    fun allDayWindowIsAlwaysAwake() {
        val allDay = WakingHours(0, 24 * 60)
        assertTrue(allDay.contains(0))
        assertTrue(allDay.contains(1439))
        assertTrue(WakingHours(420, 420).contains(100), "start == end means all day")
    }
}
