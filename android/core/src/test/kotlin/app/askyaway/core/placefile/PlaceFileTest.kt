package app.askyaway.core.placefile

import app.askyaway.core.sky.parseISO8601Millis
import java.io.File
import java.net.URI
import java.nio.file.Files
import java.time.Instant
import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray

/**
 * Place-file models, cache, freshness rules (REQ-SKY-004) and the request builder (REQ-PLC-004).
 * Port of the Swift PlaceFileTests. The network is a fake: these tests never open a connection.
 */
class PlaceFileTest {
    private val sampleNames = listOf("cebu", "krakow", "tromso-polar-night")
    private val base = "https://data.example.invalid"
    private val cacheDir: File = Files.createTempDirectory("askyaway-test").toFile()

    @AfterTest
    fun cleanUp() {
        cacheDir.deleteRecursively()
    }

    private fun sample(name: String) = javaClass.getResource("/place-files/$name.json")!!.readText()
    private fun decodeSample(name: String) = PlaceFile.decode(sample(name))
    private fun at(iso: String) = Instant.ofEpochMilli(parseISO8601Millis(iso)!!.toLong())

    private class FakeHttp(responses: List<Result<HttpResponse>>) : HttpClient {
        val requests = mutableListOf<HttpRequest>()
        private val queue = ArrayDeque(responses)
        override suspend fun send(request: HttpRequest): HttpResponse {
            requests += request
            return queue.removeFirst().getOrThrow()
        }
    }

    private class Offline : Exception("offline")

    private fun ok(name: String) = Result.success(HttpResponse(200, sample(name).encodeToByteArray()))
    private fun service(http: FakeHttp, now: Instant) = PlaceFileService(base, http, PlaceFileCache(cacheDir), clock = { now })

    // Models

    @Test
    fun allSamplePlaceFilesDecode() {
        val dir = File(javaClass.getResource("/place-files")!!.toURI())
        val files = dir.listFiles { f -> f.name.endsWith(".json") }!!
        assertEquals(3, files.size)
        for (f in files) {
            val place = PlaceFile.decode(f.readText())
            assertEquals(1, place.v, f.name)
            assertTrue(place.city.id.isNotEmpty(), f.name)
            assertTrue(place.hourly.size >= 48, f.name)
            assertTrue(place.sun.isNotEmpty(), f.name)
        }
    }

    @Test
    fun cebuFieldsAreDecoded() {
        val p = decodeSample("cebu")
        assertEquals("1717512", p.city.id)
        assertEquals("Cebu City", p.city.name)
        assertEquals("PH", p.city.country)
        assertEquals("Central Visayas", p.city.admin1)
        assertEquals("Asia/Manila", p.city.tz)
        assertEquals(at("2026-11-29T15:00:00Z"), p.generatedAt)
        assertEquals("open-meteo", p.source)
        assertEquals(25.3, p.now.tempC, 1e-9)
        assertEquals(2, p.now.wmoCode)
        assertEquals(55, p.now.cloudCover)
        assertFalse(p.now.isDay)
        assertEquals("wx.partly_cloudy.none.night", p.now.summaryKey)
        assertEquals(24.0, p.now.windGustKmh)
        assertNull(p.now.snowfallCm)
        assertEquals("2026-11-29T15:00:00Z", p.hourly[0].t)
    }

    @Test
    fun polarNightHasNullSunTimesAndPolarFlag() {
        val p = decodeSample("tromso-polar-night")
        assertTrue(p.sun.any { it.sunrise == null && it.sunset == null && it.polar == "night" })
    }

    @Test
    fun encodeThenDecodeIsLossless() {
        for (name in sampleNames) {
            val p = decodeSample(name)
            assertEquals(p, PlaceFile.decode(p.encode()), name)
        }
    }

    @Test
    fun polarNightEncodesExplicitNullSunTimes() {
        val text = decodeSample("tromso-polar-night").encode()
        assertTrue(text.contains("\"sunrise\":null"))
    }

    @Test
    fun momentDataKeepsNumbersAndBooleansApart() {
        val krakow = decodeSample("krakow")
        assertEquals(JsonPrimitive(0.4), krakow.moments.first().data?.get("snowfall_cm"))
        val parsed = PlaceFile.json.parseToJsonElement("""[1,false,null]""").jsonArray
        assertEquals(listOf(JsonPrimitive(1), JsonPrimitive(false), JsonNull), parsed.toList())
    }

    @Test
    fun invalidGeneratedAtFailsDecoding() {
        val text = sample("cebu").replace("\"generated_at\": \"2026-11-29T15:00:00Z\"", "\"generated_at\": \"yesterday\"")
        assertTrue(text.contains("yesterday"))
        assertFailsWith<PlaceFileException.Malformed> { PlaceFile.decode(text) }
    }

    // Freshness policy (REQ-SKY-004)

    private val policy = FetchPolicy()

    @Test
    fun refetchesWhenThereIsNoCache() {
        assertTrue(policy.shouldRefetch("1", null, Instant.now(), FetchTrigger.Scheduled))
    }

    @Test
    fun refetchesOnlyWhenCacheIsOlderThanThreeHours() {
        val now = at("2026-11-29T18:00:00Z")
        assertFalse(policy.shouldRefetch("1", now.minusSeconds(2 * 3600 + 59 * 60), now, FetchTrigger.Scheduled))
        assertFalse(policy.shouldRefetch("1", now.minusSeconds(3 * 3600), now, FetchTrigger.Scheduled))
        assertTrue(policy.shouldRefetch("1", now.minusSeconds(3 * 3600 + 1), now, FetchTrigger.Scheduled))
    }

    @Test
    fun refetchesOnForegroundEvenWhenFresh() {
        val now = at("2026-11-29T18:00:00Z")
        assertTrue(policy.shouldRefetch("1", now.minusSeconds(60), now, FetchTrigger.Foreground))
    }

    @Test
    fun refetchesOnPushOnlyForThatCity() {
        val now = at("2026-11-29T18:00:00Z")
        val fresh = now.minusSeconds(60)
        assertTrue(policy.shouldRefetch("1717512", fresh, now, FetchTrigger.Push("1717512")))
        assertFalse(policy.shouldRefetch("1717512", fresh, now, FetchTrigger.Push("3094802")))
    }

    @Test
    fun staleLabelAppearsAfterTwelveHours() {
        val now = at("2026-11-30T03:00:00Z")
        assertFalse(policy.isStale(now.minusSeconds(12 * 3600), now))
        assertTrue(policy.isStale(now.minusSeconds(12 * 3600 + 1), now))
        assertFalse(policy.isStale(now.minusSeconds(3600), now))
    }

    // Request builder (no place data on the wire)

    @Test
    fun requestUrlContainsOnlyTheCityId() {
        val r = PlaceFileRequest.make(base, "1717512")
        assertEquals("https://data.example.invalid/v1/places/1717512.json", r.url)
        assertNull(URI(r.url).query)
        assertNull(URI(r.url).fragment)
        assertEquals("GET", r.method)
        assertEquals(mapOf("Accept" to "application/json"), r.headers)
    }

    @Test
    fun requestRejectsAnythingButDigits() {
        for (bad in listOf("", "abc", "1717512?lat=10.3&lon=123.9", "17/17", "-1", "12 3", "١٢")) {
            assertFailsWith<PlaceFileException.InvalidCityId>(bad) { PlaceFileRequest.make(base, bad) }
        }
    }

    @Test
    fun requestKeepsABasePathPrefix() {
        assertEquals("https://example.invalid/api/v1/places/5.json", PlaceFileRequest.make("https://example.invalid/api/", "5").url)
        assertEquals("https://example.invalid/api/v1/places/5.json", PlaceFileRequest.make("https://example.invalid/api", "5").url)
    }

    // Cache

    @Test
    fun cacheRoundTripsAcrossInstances() {
        val place = decodeSample("krakow")
        val fetched = at("2026-11-29T16:00:00Z")
        PlaceFileCache(cacheDir).store(place, fetched)
        val loaded = assertNotNull(PlaceFileCache(cacheDir).load(place.city.id))
        assertEquals(place, loaded.place)
        assertEquals(fetched, loaded.fetchedAt)
        assertNull(PlaceFileCache(cacheDir).load("999"))
    }

    @Test
    fun cacheTreatsCorruptFileAsMissing() {
        cacheDir.mkdirs()
        File(cacheDir, "1717512.json").writeText("not json")
        assertNull(PlaceFileCache(cacheDir).load("1717512"))
    }

    // Service

    @Test
    fun coldCacheFetchesStoresAndSendsOnlyTheCityIdUrl() = runTest {
        val http = FakeHttp(listOf(ok("cebu")))
        val result = service(http, at("2026-11-29T15:30:00Z")).place("1717512", FetchTrigger.Scheduled)
        assertEquals(PlaceFileResult.Origin.NETWORK, result.origin)
        assertEquals("1717512", result.place.city.id)
        assertFalse(result.isStale)
        assertEquals(listOf("https://data.example.invalid/v1/places/1717512.json"), http.requests.map { it.url })
        assertNotNull(PlaceFileCache(cacheDir).load("1717512"))
    }

    @Test
    fun freshCacheIsServedWithoutANetworkRequest() = runTest {
        val http = FakeHttp(listOf(ok("cebu")))
        service(http, at("2026-11-29T15:30:00Z")).place("1717512", FetchTrigger.Scheduled)
        val again = service(http, at("2026-11-29T18:00:00Z")).place("1717512", FetchTrigger.Scheduled)
        assertEquals(PlaceFileResult.Origin.CACHE, again.origin)
        assertEquals(1, http.requests.size)
    }

    @Test
    fun cacheOlderThanThreeHoursIsRefetched() = runTest {
        val http = FakeHttp(listOf(ok("cebu"), ok("cebu")))
        service(http, at("2026-11-29T15:30:00Z")).place("1717512", FetchTrigger.Scheduled)
        val again = service(http, at("2026-11-29T18:31:00Z")).place("1717512", FetchTrigger.Scheduled)
        assertEquals(PlaceFileResult.Origin.NETWORK, again.origin)
        assertEquals(2, http.requests.size)
    }

    @Test
    fun foregroundAndMatchingPushRefetchFreshCache() = runTest {
        val http = FakeHttp(listOf(ok("cebu"), ok("cebu"), ok("cebu")))
        val svc = service(http, at("2026-11-29T15:30:00Z"))
        svc.place("1717512", FetchTrigger.Scheduled)
        svc.place("1717512", FetchTrigger.Foreground)
        svc.place("1717512", FetchTrigger.Push("1717512"))
        svc.place("1717512", FetchTrigger.Push("3094802"))
        assertEquals(3, http.requests.size)
    }

    @Test
    fun offlineFallsBackToCacheAndLabelsStaleAfterTwelveHours() = runTest {
        val http = FakeHttp(listOf(ok("cebu"), Result.failure(Offline())))
        service(http, at("2026-11-29T15:30:00Z")).place("1717512", FetchTrigger.Scheduled)
        val later = service(http, at("2026-11-30T04:00:00Z")).place("1717512", FetchTrigger.Foreground)
        assertEquals(PlaceFileResult.Origin.CACHE, later.origin)
        assertTrue(later.isStale, "generated_at is 13h old")
    }

    @Test
    fun offlineWithoutCacheThrows() = runTest {
        val http = FakeHttp(listOf(Result.failure(Offline())))
        assertFailsWith<Offline> { service(http, Instant.now()).place("1717512", FetchTrigger.Scheduled) }
    }

    @Test
    fun non200AndMismatchedCityAreRejected() = runTest {
        val http = FakeHttp(listOf(Result.success(HttpResponse(503, ByteArray(0))), ok("krakow")))
        val svc = service(http, at("2026-11-29T15:30:00Z"))
        assertEquals(PlaceFileException.HttpStatus(503), assertFailsWith<PlaceFileException.HttpStatus> { svc.place("1717512", FetchTrigger.Scheduled) })
        assertEquals(
            PlaceFileException.CityMismatch("1717512", "3094802"),
            assertFailsWith<PlaceFileException.CityMismatch> { svc.place("1717512", FetchTrigger.Scheduled) },
        )
    }
}
