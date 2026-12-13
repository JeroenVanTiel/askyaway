package app.askyaway.core.day

import app.askyaway.core.placefile.PlaceFile
import app.askyaway.core.sky.PolarState
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Their day helpers (REQ-DAY-001, REQ-DAY-004). Port of the Swift TheirDayTests. */
class TheirDayTest {
    private fun at(iso: String) = Instant.parse(iso)
    private fun placeFile(name: String) = PlaceFile.decode(javaClass.getResource("/place-files/$name.json")!!.readText())
    private fun local(i: Instant, zone: ZoneId) = DateTimeFormatter.ofPattern("HH:mm").format(i.atZone(zone))
    private fun assertNear(want: Instant, got: Instant, seconds: Long) =
        assertTrue(abs(Duration.between(want, got).seconds) <= seconds, "$got is not within ${seconds}s of $want")

    @Test
    fun cebuBandFromTheReferenceMoment() {
        val file = placeFile("cebu")
        val now = at("2026-11-29T15:40:00Z") // 23:40 in Cebu
        val band = DaylightBand.make(now, file.city.lat, file.city.lon)
        assertNull(band.polar)
        assertEquals(listOf(false, true, false), band.segments.map { it.isDay })
        assertEquals(now, band.segments.first().start)
        assertEquals(now.plusSeconds(86400), band.segments.last().end)
        val sun = assertNotNull(file.sun.firstOrNull { it.date == "2026-11-30" })
        assertNear(at(sun.sunrise!!), assertNotNull(band.firstSunrise), 120)
        assertNear(at(sun.sunset!!), assertNotNull(band.firstSunset), 120)
    }

    @Test
    fun bandMatchesTheSkyFixtureSunTimes() {
        val band = DaylightBand.make(at("2026-11-29T15:40:00Z"), 10.3157, 123.8854)
        assertNear(at("2026-11-29T21:45:17Z"), band.firstSunrise!!, 120)
    }

    @Test
    fun daytimeStartsInADaySegment() {
        val band = DaylightBand.make(at("2026-11-30T03:00:00Z"), 10.3157, 123.8854) // 11:00 Cebu
        assertEquals(true, band.segments.first().isDay)
        assertEquals(2, band.events.size)
        assertIs<DaylightBand.Event.Sunset>(band.events[0])
    }

    @Test
    fun polarNightAndMidnightSun() {
        val night = DaylightBand.make(at("2026-12-20T11:00:00Z"), 69.6496, 18.957)
        assertEquals(PolarState.NIGHT, night.polar)
        assertEquals(listOf(false), night.segments.map { it.isDay })
        assertTrue(night.events.isEmpty())
        val day = DaylightBand.make(at("2026-06-21T22:00:00Z"), 69.6496, 18.957)
        assertEquals(PolarState.DAY, day.polar)
        assertEquals(listOf(true), day.segments.map { it.isDay })
    }

    @Test
    fun fraction() {
        val now = at("2026-11-29T15:40:00Z")
        val band = DaylightBand.make(now, 10.3157, 123.8854)
        assertEquals(0.0, band.fraction(now))
        assertEquals(0.25, band.fraction(now.plusSeconds(6 * 3600)), 1e-9)
        assertEquals(1.0, band.fraction(now.plusSeconds(48 * 3600)))
    }

    @Test
    fun tilesAreSixHoursApartOnWholeLocalHours() {
        val manila = ZoneId.of("Asia/Manila")
        assertEquals(listOf("02:00", "08:00", "14:00", "20:00"), ForecastTiles.times(at("2026-11-29T15:40:00Z"), manila).map { local(it, manila) })
        val kolkata = ZoneId.of("Asia/Kolkata")
        assertTrue(ForecastTiles.times(at("2026-11-29T15:40:00Z"), kolkata).all { local(it, kolkata).endsWith(":00") })
    }

    @Test
    fun nextThreeWithinSixtyDays() {
        val next = ComingUp.next(placeFile("cebu").days, at("2026-11-29T15:40:00Z"), ZoneId.of("Asia/Manila"))
        assertEquals(listOf("day.bonifacio_day", "day.immaculate_conception", "day.christmas_day"), next.map { it.nameKey })
    }

    @Test
    fun todayCountsAndSixtyDaysIsTheLimit() {
        val days = placeFile("cebu").days
        val manila = ZoneId.of("Asia/Manila")
        assertEquals("day.bonifacio_day", ComingUp.next(days, at("2026-11-30T02:00:00Z"), manila).first().nameKey)
        assertEquals("day.new_years_day", ComingUp.next(days, at("2026-11-05T02:00:00Z"), manila, limit = 10).last().nameKey)
        assertEquals(listOf("day.bonifacio_day"), ComingUp.next(days, at("2026-10-01T02:00:00Z"), manila, limit = 10).map { it.nameKey })
        assertTrue(ComingUp.next(emptyList(), Instant.now(), manila).isEmpty())
    }
}
