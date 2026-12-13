package app.askyaway.core.panel

import app.askyaway.core.day.CallBadge
import app.askyaway.core.day.WakingHours
import app.askyaway.core.placefile.PlaceFile
import app.askyaway.core.placefile.PlaceSky
import app.askyaway.core.placefile.WeatherSummary
import app.askyaway.core.places.PlaceCity
import app.askyaway.core.sky.Overlay
import java.io.File
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/** Ports of the Swift SkyPanelTests model rules and WeatherCaptionTests (REQ-SKY-001, REQ-SKY-002, NFR-005). */
class SkyPanelModelTest {
    private val amsterdam = ZoneId.of("Europe/Amsterdam")
    private val strings: Map<String, String> by lazy {
        val root = System.getProperty("askyaway.repoRoot") ?: error("askyaway.repoRoot is not set")
        Json.parseToJsonElement(File(root, "docs/strings/en.json").readText()).jsonObject.mapValues { it.value.jsonPrimitive.content }
    }
    private val lookup: (String, Map<String, String>) -> String? = { key, args ->
        strings[key]?.let { args.entries.fold(it) { text, (n, v) -> text.replace("{$n}", v) } }
    }
    private val spoken: (Int, TemperatureUnit) -> String = { d, _ -> "$d degrees" }

    private fun file(name: String) = PlaceFile.decode(javaClass.getResource("/place-files/$name.json")!!.readText())
    private fun cityOf(f: PlaceFile) = f.city.let { PlaceCity(it.id, it.name, it.admin1, it.country, it.lat, it.lon, it.tz) }

    private fun panel(f: PlaceFile?, city: PlaceCity, now: Instant, name: String = "Lena") = SkyPanelModel.make(
        id = "1", name = name, city = city, file = f, now = now, unit = TemperatureUnit.CELSIUS, home = amsterdam,
        homeHours = WakingHours.STANDARD, placeHours = WakingHours.STANDARD, lookup = lookup, spokenTemperature = spoken,
    )

    @Test
    fun placeFileDrivesSkyTemperatureAndStatus() {
        val f = file("krakow")
        val m = panel(f, cityOf(f), f.generatedAt)
        assertEquals("16:00", m.time)
        assertEquals(TemperatureFormat.string(f.hourly[0].tempC, TemperatureUnit.CELSIUS), m.temperature)
        assertEquals(strings["wx.snow.light.night"], m.summary)
        assertEquals(CallBadge.GOOD_TIME, m.badge)
        assertEquals(PlaceSky.sky(f, f.generatedAt), m.sky)
        assertEquals("Lena, ${f.city.name}, 16:00, ${m.temperature!!.trimEnd('°').replace('−', '-')} degrees, ${m.summary}", m.accessibilityLabel)
    }

    @Test
    fun staleAfterTwelveHours() {
        val f = file("cebu")
        fun at(minutes: Long) = panel(f, cityOf(f), f.generatedAt.plus(Duration.ofMinutes(minutes)), "Mama")
        assertFalse(at(11 * 60 + 54).isStale)
        assertTrue(at(12 * 60 + 30).isStale)
        // The label's key is not in docs/strings yet: nothing is rendered until it is.
        assertEquals(lookup(SkyPanelModel.STALE_LABEL_KEY, mapOf("hours" to "12")), at(12 * 60 + 30).staleLabel)
        assertNull(at(11 * 60 + 54).staleLabel)
    }

    @Test
    fun noPlaceFileYetShowsAClearSkyAndNoTemperature() {
        val city = PlaceCity("1717512", "Cebu City", null, "PH", 10.3157, 123.8854, "Asia/Manila")
        val m = panel(null, city, Instant.ofEpochSecond(1_764_430_800), "Mama")
        assertNull(m.temperature)
        assertEquals("", m.summary)
        assertFalse(Overlay.RAIN in m.sky.overlays)
        assertEquals("Mama, Cebu City, ${m.time}", m.accessibilityLabel)
    }

    @Test
    fun unknownSummaryKeyShowsNothing() {
        val f = file("krakow")
        val m = SkyPanelModel.make(
            "1", "X", cityOf(f), f.generatedAt, PlaceSky.sky(f, f.generatedAt), tempC = null, summaryKey = "wx.nope",
            generatedAt = null, unit = TemperatureUnit.CELSIUS, badge = CallBadge.NONE, lookup = lookup, spokenTemperature = spoken,
        )
        assertEquals("", m.summary)
        assertEquals("X, ${f.city.name}, ${m.time}", m.accessibilityLabel)
    }

    /** cebu.json: generated 15:00Z (23:00 in Cebu) with a night key; 00:53Z the next day the sun is up. */
    @Test
    fun staleNightKeyBecomesADayCaptionWhenTheSunIsUp() {
        val f = file("cebu")
        assertEquals("wx.partly_cloudy.none.night", f.now.summaryKey)
        val m = panel(f, cityOf(f), f.generatedAt.plus(Duration.ofMinutes(9 * 60 + 53)), "Mama")
        assertEquals("08:53", m.time)
        assertEquals(strings["wx.partly_cloudy.none.day"], m.summary)
        assertNotEquals(strings["wx.partly_cloudy.none.night"], m.summary)
    }

    @Test
    fun freshFileKeepsItsOwnKey() {
        val f = file("cebu")
        assertEquals("wx.partly_cloudy.none.night", WeatherSummary.key(f, f.generatedAt.plus(Duration.ofMinutes(10))))
    }

    @Test
    fun summaryKeysMatchThePipeline() {
        assertEquals("wx.clear.none.day", WeatherSummary.key(0, true))
        assertEquals("wx.rain.heavy.night", WeatherSummary.key(82, false))
        assertEquals("wx.snow.light.day", WeatherSummary.key(77, true))
        assertEquals("wx.fog.none.day", WeatherSummary.key(12, true))
        assertEquals("wx.thunderstorm.none.night", WeatherSummary.key(97, false))
        assertEquals("wx.overcast.none.day", WeatherSummary.key(30, true))
        // Every derived key has copy in the catalogue.
        for (code in 0..99) for (day in listOf(true, false)) {
            val key = WeatherSummary.key(code, day)
            assertTrue(key in strings, key)
        }
    }

    @Test
    fun temperatureFormat() {
        assertEquals("27°", TemperatureFormat.string(26.6, TemperatureUnit.CELSIUS))
        assertEquals("−1°", TemperatureFormat.string(-1.4, TemperatureUnit.CELSIUS))
        assertEquals("0°", TemperatureFormat.string(-0.4, TemperatureUnit.CELSIUS))
        assertEquals("−3°", TemperatureFormat.string(-2.5, TemperatureUnit.CELSIUS))
        assertEquals("81°", TemperatureFormat.string(27.0, TemperatureUnit.FAHRENHEIT))
    }
}
