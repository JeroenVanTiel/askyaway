package app.askyaway.core.sky

import java.io.File
import kotlin.math.abs
import kotlin.math.max
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.double
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/** Conformance of the Kotlin sky model with /fixtures/sky/\*.json (sky-fixture.v1). */
class SkyFixtureTest {
    private class Fixture(val name: String, val inputs: JsonObject, val expected: JsonObject, val tolerance: JsonObject)

    private fun loadFixtures(): List<Fixture> {
        val dir = File(assertNotNull(javaClass.getResource("/sky")).toURI())
        return dir.listFiles { f -> f.name.endsWith(".json") }!!.sortedBy { it.name }.map {
            val o = Json.parseToJsonElement(it.readText()).jsonObject
            Fixture(o.str("name")!!, o.getValue("inputs").jsonObject, o.getValue("expected").jsonObject, o.getValue("tolerance").jsonObject)
        }
    }

    private fun JsonObject.el(k: String): JsonElement? = this[k]?.takeUnless { it is JsonNull }
    private fun JsonObject.str(k: String) = el(k)?.jsonPrimitive?.content
    private fun JsonObject.num(k: String) = el(k)?.jsonPrimitive?.double
    private fun JsonObject.strings(k: String) = getValue(k).jsonArray.map { it.jsonPrimitive.content }

    private fun compute(fx: Fixture): SkyExpected {
        val i = fx.inputs
        return computeSky(
            SkyInputs(
                lat = i.num("lat")!!, lon = i.num("lon")!!, timeUtc = i.str("time_utc")!!,
                cloudCover = i.num("cloud_cover")!!, precipMm = i.num("precip_mm")!!,
                snowfallCm = i.num("snowfall_cm")!!, wmoCode = i.getValue("wmo_code").jsonPrimitive.int,
                windGustKmh = i.num("wind_gust_kmh"), tempC = i.num("temp_c"),
            ),
        )
    }

    private fun channels(hex: String) = (0 until 3).map { hex.substring(1 + 2 * it, 3 + 2 * it).toInt(16) }

    private fun assertColour(got: String, want: String, tol: Int, what: String) {
        for ((g, w) in channels(got).zip(channels(want))) assertTrue(abs(g - w) <= tol, "$what: got $got, want $want")
    }

    /** The 12 cases of spec 8.4 plus the wind and storm cases (spec 0.2.5) and heat (spec 0.2.6). */
    @Test
    fun allSixteenFixturesAreLoaded() {
        val names = loadFixtures().map { it.name }
        assertEquals(16, names.size)
        for (n in listOf("amsterdam_windy_day", "wellington_storm_night", "darwin_thunderstorm_gusts", "phoenix_heat_afternoon")) {
            assertTrue(n in names, n)
        }
    }

    @Test
    fun skyModelMatchesEveryFixture() {
        for (fx in loadFixtures()) {
            val got = compute(fx)
            val w = fx.expected
            val t = fx.tolerance
            val n = fx.name
            val angle = t.num("angle_deg")!!
            val colour = t.getValue("colour_channel").jsonPrimitive.int
            assertEquals(w.num("sun_altitude_deg")!!, got.sunAltitudeDeg, angle, "$n sun altitude")
            assertEquals(w.num("sun_azimuth_deg")!!, got.sunAzimuthDeg, angle, "$n sun azimuth")
            assertEquals(w.num("moon_altitude_deg")!!, got.moonAltitudeDeg, angle, "$n moon altitude")
            assertEquals(w.num("moon_azimuth_deg")!!, got.moonAzimuthDeg, angle, "$n moon azimuth")
            assertEquals(w.num("moon_phase")!!, got.moonPhase, 0.0005, "$n moon phase")
            val gradient = w.strings("gradient")
            for (k in 0 until 3) assertColour(got.gradient[k], gradient[k], colour, "$n gradient[$k]")
            assertColour(got.horizon, w.str("horizon")!!, colour, "$n horizon")
            assertEquals(w.strings("overlays"), got.overlays.map { it.wire }, "$n overlays")
            assertEquals(w.str("weather"), got.weather.wire, "$n weather")
            assertEquals(w.str("light"), got.light.wire, "$n light")
            assertColour(got.cloud, w.str("cloud")!!, colour, "$n cloud")
            assertColour(got.cloudGrey, w.str("cloud_grey")!!, colour, "$n cloud_grey")
            assertColour(got.fog, w.str("fog")!!, colour, "$n fog")
            for ((g, key) in listOf(got.sunX to "sun_x", got.moonX to "moon_x")) {
                val want = w.num(key)
                assertEquals(want == null, g == null, "$n $key presence")
                if (g != null && want != null) assertEquals(want, g, 0.0005, "$n $key")
            }
            for ((g, key) in listOf(got.sunriseUtc to "sunrise_utc", got.sunsetUtc to "sunset_utc")) {
                val want = w.str(key)
                assertEquals(want == null, g == null, "$n $key presence")
                if (g != null && want != null) {
                    val minutes = abs(parseISO8601Millis(g)!! - parseISO8601Millis(want)!!) / 60_000
                    assertTrue(minutes <= t.num("minutes")!!, "$n $key: $g vs $want")
                }
            }
        }
    }

    /** The port should be far tighter than the contract tolerances; this records the actual maxima. */
    @Test
    fun deviationsAreFarInsideTolerance() {
        var maxAngle = 0.0
        var maxPhase = 0.0
        var maxColour = 0
        var maxEventSeconds = 0.0
        for (fx in loadFixtures()) {
            val got = compute(fx)
            val w = fx.expected
            maxAngle = maxOf(
                maxAngle, abs(got.sunAltitudeDeg - w.num("sun_altitude_deg")!!),
                abs(got.sunAzimuthDeg - w.num("sun_azimuth_deg")!!), abs(got.moonAltitudeDeg - w.num("moon_altitude_deg")!!),
            )
            maxPhase = max(maxPhase, abs(got.moonPhase - w.num("moon_phase")!!))
            for ((g, x) in (got.gradient + got.horizon).zip(w.strings("gradient") + w.str("horizon")!!)) {
                for ((a, b) in channels(g).zip(channels(x))) maxColour = max(maxColour, abs(a - b))
            }
            for ((g, key) in listOf(got.sunriseUtc to "sunrise_utc", got.sunsetUtc to "sunset_utc")) {
                val x = w.str(key)
                if (g != null && x != null) maxEventSeconds = max(maxEventSeconds, abs(parseISO8601Millis(g)!! - parseISO8601Millis(x)!!) / 1000)
            }
        }
        println("SKY MAX DEVIATION angle_deg=$maxAngle moon_phase=$maxPhase colour_channel=$maxColour event_seconds=$maxEventSeconds")
        assertTrue(maxAngle <= 0.0011)
        assertTrue(maxPhase <= 0.0011)
        assertTrue(maxColour <= 1)
        assertTrue(maxEventSeconds <= 1)
    }

    @Test
    fun isoRoundTrip() {
        val ms = parseISO8601Millis("2026-11-29T15:40:00Z")!!
        assertEquals("2026-11-29T15:40:00Z", formatISO8601Seconds(ms))
        assertEquals(ms - 3_600_000, parseISO8601Millis("2026-11-29T15:40:00+01:00"))
        assertEquals(null, parseISO8601Millis("2026-11-29 nonsense"))
    }
}
