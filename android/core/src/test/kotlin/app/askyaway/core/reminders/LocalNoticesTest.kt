package app.askyaway.core.reminders

import app.askyaway.core.day.DayText
import app.askyaway.core.placefile.PlaceFile
import app.askyaway.core.places.Place
import app.askyaway.core.places.PlaceCity
import app.askyaway.core.settings.Settings
import java.io.File
import java.time.Instant
import java.time.ZoneId
import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/** The combined local plan (REQ-DAY-005, REQ-DAY-006, REQ-DAY-007), with the English catalogue. */
class LocalNoticesTest {
    private val amsterdam = ZoneId.of("Europe/Amsterdam")
    private val text: DayText by lazy {
        val root = System.getProperty("askyaway.repoRoot") ?: error("askyaway.repoRoot is not set")
        val strings = Json.parseToJsonElement(File(root, "docs/strings/en.json").readText()).jsonObject.mapValues { it.value.jsonPrimitive.content }
        DayText(
            locale = Locale.forLanguageTag("en-GB"),
            lookup = { key, args -> strings[key]?.let { args.entries.fold(it) { s, (n, v) -> s.replace("{$n}", v) } } },
            spokenTemperature = { d, _ -> "$d degrees" },
            relativeDay = { at, _, zone -> at.atZone(zone).toLocalDate().toString() },
        )
    }
    private fun file(name: String) = PlaceFile.decode(javaClass.getResource("/place-files/$name.json")!!.readText())
    private val krakow = file("krakow")
    private val cebu = file("cebu")
    private fun place(id: String, name: String, f: PlaceFile, awake: Boolean = false) =
        Place(id, name, f.city.let { PlaceCity(it.id, it.name, it.admin1, it.country, it.lat, it.lon, it.tz) }, order = 0,
            createdAt = "2026-11-01T00:00:00Z", awakeReminder = awake)
    private val lena = place("lena", "Lena", krakow)
    private val files = mapOf(krakow.city.id to krakow, cebu.city.id to cebu)

    @Test
    fun importantDayRemindsThreeDaysBeforeAndOnTheDayAtNineHomeTime() {
        val plan = LocalNotices.plan(listOf(lena), files, Settings(), amsterdam, Instant.parse("2026-11-29T15:40:00Z"), text)
        val days = plan.filter { it.id.startsWith("reminder.") }
        assertEquals(listOf("reminder.lena.2026-12-06.3", "reminder.lena.2026-12-06.0"), days.map { it.id })
        assertEquals(listOf(Instant.parse("2026-12-03T08:00:00Z"), Instant.parse("2026-12-06T08:00:00Z")), days.map { it.fireAt })
        assertEquals("St. Nicholas Day", days[0].title)
        assertEquals("In 3 days it is St. Nicholas Day where Lena is.", days[0].body)
        assertEquals("Today it is St. Nicholas Day where Lena is.", days[1].body)
    }

    @Test
    fun switchesDecideWhatIsPlanned() {
        val now = Instant.parse("2027-03-20T12:00:00Z")
        val mama = place("mama", "Mama", cebu, awake = true)
        val all = LocalNotices.plan(listOf(mama), files, Settings(), amsterdam, now, text)
        assertTrue(all.any { it.id.startsWith("awake.mama.") })
        val offset = all.single { it.id.startsWith("offset.mama.") }
        assertEquals("Time difference changes", offset.title)
        assertTrue("Mama" in offset.body, offset.body)
        assertEquals("Good time to call Mama.", all.first { it.id.startsWith("awake.") }.body)

        val off = Settings(notifyOff = setOf(LocalNotices.OFFSET_CHANGE, LocalNotices.IMPORTANT_DAY))
        val quiet = LocalNotices.plan(listOf(mama.copy(awakeReminder = false)), files, off, amsterdam, now, text)
        assertEquals(emptyList(), quiet)
    }

    @Test
    fun keepsTheNearestSixty() {
        val many = (1..12).map { place("p$it", "P$it", cebu, awake = true) }
        val plan = LocalNotices.plan(many, files, Settings(), amsterdam, Instant.parse("2027-03-20T12:00:00Z"), text)
        assertEquals(LocalNotices.MAX_PENDING, plan.size)
        assertEquals(plan.sortedBy { it.fireAt }, plan)
    }
}
