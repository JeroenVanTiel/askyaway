package app.askyaway.core.day

import app.askyaway.core.panel.TemperatureUnit
import app.askyaway.core.placefile.PlaceFile
import app.askyaway.core.places.PlaceCity
import java.io.File
import java.time.Instant
import java.time.ZoneId
import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/**
 * Port of the Swift TheirDayTests: Mama in Cebu, home Amsterdam, at the spec's reference moment
 * 2026-11-29T16:40+01:00 (REQ-DAY-001, REQ-DAY-002, REQ-DAY-004).
 */
class TheirDayModelTest {
    private val amsterdam = ZoneId.of("Europe/Amsterdam")
    private val now = Instant.parse("2026-11-29T15:40:00Z")

    private val text: DayText by lazy {
        val root = System.getProperty("askyaway.repoRoot") ?: error("askyaway.repoRoot is not set")
        val strings = Json.parseToJsonElement(File(root, "docs/strings/en.json").readText()).jsonObject.mapValues { it.value.jsonPrimitive.content }
        DayText(
            locale = Locale.forLanguageTag("en-GB"),
            lookup = { key, args -> strings[key]?.let { args.entries.fold(it) { s, (n, v) -> s.replace("{$n}", v) } } },
            spokenTemperature = { d, _ -> "$d degrees" },
            relativeDay = { at, now, zone ->
                when (at.atZone(zone).toLocalDate().toEpochDay() - now.atZone(zone).toLocalDate().toEpochDay()) {
                    0L -> "today"
                    1L -> "tomorrow"
                    else -> at.atZone(zone).toLocalDate().toString()
                }
            },
        )
    }

    private fun model(placeHours: WakingHours = WakingHours.STANDARD, withFile: Boolean = true): TheirDayModel {
        val f = PlaceFile.decode(javaClass.getResource("/place-files/cebu.json")!!.readText())
        val city = f.city.let { PlaceCity(it.id, it.name, it.admin1, it.country, it.lat, it.lon, it.tz) }
        return TheirDayModel.make(
            "Mama", city, if (withFile) f else null, now, TemperatureUnit.CELSIUS, amsterdam, WakingHours.STANDARD, placeHours, text,
        )
    }

    @Test
    fun header() {
        val m = model()
        assertEquals("Mama", m.name)
        assertEquals("Cebu City, Philippines", m.cityLine)
        assertEquals("23:40", m.time)
        assertTrue(m.bottomLine.startsWith("Sunday · "), m.bottomLine)
        assertTrue(m.headerAccessibilityLabel.startsWith("Mama, Cebu City, 23:40, "), m.headerAccessibilityLabel)
    }

    @Test
    fun ticksShowTheirTimeAboveAndYourTimeBelow() {
        val m = model()
        assertEquals(listOf("00:00", "06:00", "12:00", "18:00"), m.ticks.map { it.placeLabel })
        assertEquals(listOf("17:00", "23:00", "05:00", "11:00"), m.ticks.map { it.homeLabel })
        assertEquals(20.0 / (24 * 60), m.ticks[0].fraction, 1e-9)
    }

    @Test
    fun sunriseAndSunsetFromTheSunModel() {
        val m = model()
        val rise = assertNotNull(m.sunrise)
        val set = assertNotNull(m.sunset)
        assertTrue(rise in listOf("05:44", "05:45", "05:46", "05:47", "05:48"), rise)
        assertTrue(set in listOf("17:19", "17:20", "17:21", "17:22", "17:23"), set)
        assertEquals(listOf(false, true, false), m.band.segments.map { it.isDay })
    }

    @Test
    fun callWindowLine() {
        val m = model()
        val span = assertNotNull(m.callWindowSpan)
        assertEquals((14 * 60 + 20) / 1440.0, span.start, 1e-6)
        assertEquals((23 * 60 + 20) / 1440.0, span.endInclusive, 1e-6)
        // UI example 3: "Good time to call: tomorrow 07:00–16:00".
        assertEquals(TheirDayModel.CallLine.Sentence("Good time to call: tomorrow 07:00–16:00"), m.callLine)
    }

    @Test
    fun noOverlapSaysSo() {
        // 07:00–08:00 Cebu is 00:00–01:00 Amsterdam, when home is asleep: never an overlap.
        val m = model(placeHours = WakingHours(7 * 60, 8 * 60))
        assertNull(m.callWindowSpan)
        when (val line = m.callLine) {
            is TheirDayModel.CallLine.Sentence -> assertEquals("No shared waking hours today", line.text)
            is TheirDayModel.CallLine.Titled -> {
                assertEquals("No shared waking hours today", line.title)
                assertTrue(line.detail.startsWith("Next call window:"), line.detail)
            }
            TheirDayModel.CallLine.None -> error("no call line")
        }
    }

    @Test
    fun fourTilesAtSixHourSteps() {
        val m = model()
        assertEquals(listOf("02:00", "08:00", "14:00", "20:00"), m.tiles.map { it.time })
        assertTrue(m.tiles.all { it.temperature != null })
        assertTrue(m.tiles[0].accessibilityLabel.startsWith("02:00, "))
        assertEquals(emptyList(), model(withFile = false).tiles.mapNotNull { it.temperature })
    }

    @Test
    fun comingUpThere() {
        val m = model()
        assertEquals("Coming up", m.comingUpTitle)
        assertEquals(listOf("Bonifacio Day", "Feast of the Immaculate Conception", "Christmas Day"), m.comingUp.map { it.name })
        assertEquals("Mon 30 Nov", m.comingUp.first().dayLabel)
    }

    @Test
    fun offsetLineWithinSevenDays() {
        val f = PlaceFile.decode(javaClass.getResource("/place-files/cebu.json")!!.readText())
        val city = f.city.let { PlaceCity(it.id, it.name, it.admin1, it.country, it.lat, it.lon, it.tz) }
        val m = TheirDayModel.make(
            "Mama", city, f, Instant.parse("2027-03-22T12:00:00Z"), TemperatureUnit.CELSIUS, amsterdam,
            WakingHours.STANDARD, WakingHours.STANDARD, text,
        )
        assertEquals("From Sunday, Mama is 6h ahead instead of 7h ahead.", m.offsetLine)
        assertNull(model().offsetLine)
        assertEquals("5,5", OffsetText.hours(5 * 3600 + 1800, Locale.forLanguageTag("nl")))
    }
}
