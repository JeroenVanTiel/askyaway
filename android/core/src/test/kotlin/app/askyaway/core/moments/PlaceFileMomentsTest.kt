package app.askyaway.core.moments

import app.askyaway.core.panel.TemperatureUnit
import app.askyaway.core.placefile.PlaceFile
import app.askyaway.core.placefile.WeatherSummary
import app.askyaway.core.push.PushPayload
import app.askyaway.core.places.Place
import app.askyaway.core.places.PlaceCity
import java.io.File
import java.time.Instant
import java.time.ZoneId
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/** Moments from place files (port of MomentCenter.processPlaceFiles) and the sky card (T078 parity). */
class PlaceFileMomentsTest {
    private val strings: Map<String, String> by lazy {
        val root = System.getProperty("askyaway.repoRoot") ?: error("askyaway.repoRoot is not set")
        Json.parseToJsonElement(File(root, "docs/strings/en.json").readText()).jsonObject.mapValues { it.value.jsonPrimitive.content }
    }
    private val lookup: (String, Map<String, String>) -> String? = { key, args ->
        strings[key]?.let { (args + ("app" to "A Sky Away")).entries.fold(it) { text, (n, v) -> text.replace("{$n}", v) } }
    }
    private val krakow = PlaceFile.decode(javaClass.getResource("/place-files/krakow.json")!!.readText())
    private val city = krakow.city.let { PlaceCity(it.id, it.name, it.admin1, it.country, it.lat, it.lon, it.tz) }
    private fun place(id: String = "p1", created: String = "2026-11-01T00:00:00Z", name: String = "Lena") =
        Place(id, name, city, order = 0, createdAt = created)

    private val snowAt = Instant.parse("2026-11-29T14:00:00Z")
    private val policy = MomentPolicy(ZoneId.of("Europe/Amsterdam"))

    @Test
    fun aRecentMomentBecomesACandidate() {
        val found = PlaceFileMoments.candidates(listOf(place()), mapOf(city.id to krakow), snowAt.plusSeconds(3600))
        assertEquals(1, found.size)
        val c = found.single()
        assertEquals("first_snow-3094802-20261129", c.momentId)
        assertEquals("first_snow", c.type)
        assertEquals(MomentSeverity.NORMAL, c.severity)
        assertEquals(snowAt, c.at)
    }

    @Test
    fun oldMomentsAndMomentsBeforeThePlaceWereAddedAreSkipped() {
        val files = mapOf(city.id to krakow)
        assertTrue(PlaceFileMoments.candidates(listOf(place()), files, snowAt.plusSeconds(8 * 86400)).isEmpty())
        assertTrue(PlaceFileMoments.candidates(listOf(place(created = "2026-11-30T00:00:00Z")), files, snowAt.plusSeconds(86400)).isEmpty())
        assertTrue(PlaceFileMoments.candidates(listOf(place()), emptyMap(), snowAt).isEmpty())
    }

    @Test
    fun theFirstNotifiesAndARefreshDoesNotNotifyAgain() {
        val now = snowAt.plusSeconds(3600)
        val candidates = PlaceFileMoments.candidates(listOf(place()), mapOf(city.id to krakow), now)
        val (ledger, ready) = PlaceFileMoments.process(MomentLedger(), candidates, { true }, false, policy, now)
        assertEquals(listOf("first_snow-3094802-20261129"), ready.map { it.momentId })
        val (again, readyAgain) = PlaceFileMoments.process(ledger, candidates, { true }, false, policy, now.plusSeconds(600))
        assertTrue(readyAgain.isEmpty())
        assertEquals(1, again.records.size)
        assertTrue(PlaceFileMoments.quiet(again, "p1", now).isEmpty(), "a notified moment is not a quiet line")
    }

    @Test
    fun aSwitchedOffTypeIsKeptAsAQuietLine() {
        val now = snowAt.plusSeconds(3600)
        val candidates = PlaceFileMoments.candidates(listOf(place()), mapOf(city.id to krakow), now)
        val (ledger, ready) = PlaceFileMoments.process(MomentLedger(), candidates, { it != "first_snow" }, false, policy, now)
        assertTrue(ready.isEmpty())
        val quiet = PlaceFileMoments.quiet(ledger, "p1", now)
        assertEquals(listOf(SuppressionReason.TYPE_DISABLED), quiet.map { it.suppressed })
        assertTrue(PlaceFileMoments.quiet(ledger, "p1", now.plusSeconds(8 * 86400)).isEmpty())
    }

    @Test
    fun notificationTextUsesTheNameAndCity() {
        val c = MomentCandidate("p1", city.id, "m", "first_snow", MomentSeverity.NORMAL, snowAt)
        val text = PlaceFileMoments.text(c, place(), krakow, lookup)!!
        assertEquals("First snow in Kraków", text.title)
        assertEquals("It has started snowing near Lena.", text.body)
    }

    @Test
    fun holidayTomorrowNamesTheHoliday() {
        val c = MomentCandidate("p1", city.id, "h", "holiday_tomorrow", MomentSeverity.NORMAL, Instant.parse("2026-12-23T10:00:00Z"))
        val text = PlaceFileMoments.text(c, place(), krakow, lookup)!!
        assertFalse('{' in text.title, text.title)
        assertTrue("Kraków" in text.title)
    }

    @Test
    fun theCardNeverCarriesTheName() {
        val card = SkyCardModel.make("storm", place(name = "Zyxwa"), krakow, snowAt, TemperatureUnit.CELSIUS, lookup)
        assertTrue("Zyxwa" in card.headline, "the headline on screen uses the name")
        val texts = card.imageTexts("Thinking of you.")
        assertTrue(texts.none { "Zyxwa" in it }, texts.toString())
        val share = card.shareText("Thinking of you.", "https://askyaway.app")
        assertFalse("Zyxwa" in share)
        assertEquals("Thinking of you.\nhttps://askyaway.app/s/3094802", share)
        assertEquals("https://askyaway.app/s/3094802", card.shareText("  ", "https://askyaway.app/"))
        assertEquals("Storm expected", card.cardTitle)
        assertEquals(strings["moment.warning_note"], card.warningNote)
        assertEquals("A sky from A Sky Away", card.signature)
    }

    @Test
    fun onlyWarningCardsCarryTheNote() {
        assertNull(SkyCardModel.make("first_snow", place(), krakow, snowAt, TemperatureUnit.CELSIUS, lookup).warningNote)
        assertNull(SkyCardModel.make("first_snow", place(), null, snowAt, TemperatureUnit.CELSIUS, lookup).temperature)
    }

    @Test
    fun sendThisSkyHasNoMomentAndNeverCarriesTheName() {
        val card = SkyCardModel.now(place(name = "Zyxwa"), krakow, snowAt, TemperatureUnit.CELSIUS, lookup)
        assertFalse(card.isMoment)
        assertEquals("The sky where Zyxwa is now", card.headline)
        assertNull(card.detail)
        assertNull(card.warningNote)
        assertEquals(strings[WeatherSummary.key(krakow, snowAt)], card.cardTitle)
        assertTrue(card.cardTitle!!.isNotEmpty())
        val texts = card.imageTexts("Thinking of you.")
        assertTrue(texts.none { "Zyxwa" in it }, texts.toString())
        assertEquals("Thinking of you.\nhttps://askyaway.app/s/3094802", card.shareText("Thinking of you.", "https://askyaway.app"))
    }

    @Test
    fun sendThisSkyWithoutAPlaceFileHasNoTitleOrTemperature() {
        val card = SkyCardModel.now(place(), null, snowAt, TemperatureUnit.CELSIUS, lookup)
        assertNull(card.cardTitle)
        assertNull(card.temperature)
        assertEquals(city.name, card.cityName)
    }

    @Test
    fun aPushReachesEveryPlaceInThatCityAndUsesTheFileTime() {
        val push = PushPayload(city.id, "first_snow-3094802-20261129", "first_snow", MomentSeverity.NORMAL)
        val other = Place("p9", "Ana", city.copy(id = "1"), order = 1, createdAt = "2026-11-01T00:00:00Z")
        val found = PlaceFileMoments.pushCandidates(push, listOf(place("p1"), place("p2", name = "Tom"), other), krakow, snowAt.plusSeconds(3600))
        assertEquals(listOf("p1", "p2"), found.map { it.placeId })
        assertTrue(found.all { it.at == snowAt }, "the file's moment time")
        val later = Instant.parse("2026-12-14T12:00:00Z")
        assertEquals(later, PlaceFileMoments.pushCandidates(push.copy(momentId = "qa-1"), listOf(place()), krakow, later).single().at)
    }
}
