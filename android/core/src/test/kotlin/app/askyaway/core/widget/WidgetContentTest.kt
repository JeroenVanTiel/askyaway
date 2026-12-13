package app.askyaway.core.widget

import app.askyaway.core.panel.TemperatureUnit
import app.askyaway.core.panel.clock
import app.askyaway.core.placefile.PlaceFile
import app.askyaway.core.placefile.PlaceSky
import app.askyaway.core.places.PlaceCity
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Port of the iOS widget TimelineTests that apply to a single frame (T068, T095). */
class WidgetContentTest {
    private fun file(name: String) = PlaceFile.decode(javaClass.getResource("/place-files/$name.json")!!.readText())

    private fun place(file: PlaceFile, name: String) = file.city.let {
        WidgetPlace("test-${it.id}", name, PlaceCity(it.id, it.name, it.admin1, it.country, it.lat, it.lon, it.tz))
    }

    /** A catalogue with every key: "key{arg=value,...}". */
    private val lookup: (String, Map<String, String>) -> String? = { key, args ->
        if (args.isEmpty()) key else key + args.toSortedMap().entries.joinToString(",", "{", "}") { "${it.key}=${it.value}" }
    }

    private fun content(file: PlaceFile?, place: WidgetPlace?, now: Instant, lookup: (String, Map<String, String>) -> String? = this.lookup) =
        WidgetModel.content(place, file, now, TemperatureUnit.CELSIUS, home = null, deviceZone = ZoneId.of("Europe/Amsterdam"), lookup = lookup, time = ::clock)

    @Test
    fun anActiveMomentIsTheStatusLine() {
        val f = file("krakow") // first_snow at 14:00Z, one hour before generated_at
        val c = content(f, place(f, "Lena"), f.generatedAt)
        assertEquals("moment.first_snow.title{city=Kraków}", c.statusLine)
        // A day after the moment it is no longer shown: the weather summary takes over.
        val later = content(f, place(f, "Lena"), f.generatedAt.plus(Duration.ofHours(24)))
        assertTrue(later.statusLine!!.startsWith("wx."))
    }

    @Test
    fun aMomentWithoutCopyIsSkipped() {
        val f = file("krakow")
        val noMoments: (String, Map<String, String>) -> String? = { key, args -> if (key.startsWith("moment.")) null else lookup(key, args) }
        assertTrue(content(f, place(f, "Lena"), f.generatedAt, noMoments).statusLine!!.startsWith("wx."))
        assertNull(WidgetModel.moment(f, "Kraków", f.generatedAt) { false })
    }

    @Test
    fun skyAndTemperatureComeFromTheNearestHour() {
        val f = file("cebu")
        val at = f.generatedAt.plus(Duration.ofHours(5))
        val c = content(f, place(f, "Mama"), at)
        assertEquals(PlaceSky.sky(f, at), c.sky)
        val hour = assertNotNull(PlaceSky.nearestHour(f, at))
        assertEquals("${Math.round(hour.tempC)}°", c.temperature)
        assertEquals("Asia/Manila", c.zone)
        assertTrue(c.accessibilityLabel.startsWith("Mama, web.card.label{city=Cebu City,"))
    }

    @Test
    fun withoutACachedFileTheSkyFollowsTheSun() {
        val f = file("cebu")
        val p = place(f, "Mama")
        val c = content(null, p, f.generatedAt)
        assertEquals(PlaceSky.clearSky(p.city, f.generatedAt), c.sky)
        assertNull(c.temperature)
        assertNull(c.statusLine)
    }

    @Test
    fun noPlaceIsTheEmptyStateWithTheBrandUnbroken() {
        val brandLookup: (String, Map<String, String>) -> String? = { key, args -> if (key == "web.brand") "A Sky Away" else lookup(key, args) }
        val c = content(null, null, Instant.parse("2026-12-13T12:00:00Z"), brandLookup)
        assertNull(c.place)
        assertEquals("widget.empty{app=A Sky Away}", c.emptyText)
        assertEquals(c.emptyText, c.accessibilityLabel)
        assertEquals("Europe/Amsterdam", c.zone)
        // Equator at the zone's longitude: +1 h in winter is 15° east.
        assertEquals(PlaceSky.clearSky(PlaceCity("", "", null, "", 0.0, 15.0, "Europe/Amsterdam"), Instant.parse("2026-12-13T12:00:00Z")), c.sky)
    }
}
