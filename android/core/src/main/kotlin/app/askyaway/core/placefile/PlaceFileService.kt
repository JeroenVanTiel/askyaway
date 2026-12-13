// HTTP behind an interface (the app implements it; tests use a fake), the request builder, and the
// service that combines cache, freshness policy and network. Port of the Swift PlaceFileService.
package app.askyaway.core.placefile

import java.time.Instant

data class HttpRequest(val url: String, val method: String, val headers: Map<String, String>)

class HttpResponse(val status: Int, val body: ByteArray)

fun interface HttpClient {
    suspend fun send(request: HttpRequest): HttpResponse
}

sealed class PlaceFileException(message: String) : Exception(message) {
    data class InvalidCityId(val cityId: String) : PlaceFileException("invalid city id \"$cityId\"")
    data class HttpStatus(val status: Int) : PlaceFileException("place file request answered $status")
    data class CityMismatch(val requested: String, val received: String) :
        PlaceFileException("asked for city $requested, got $received")
    class Malformed(detail: String) : PlaceFileException("malformed place file: $detail")
}

object PlaceFileRequest {
    /**
     * `GET <base>/v1/places/<city_id>.json`. The city id is the only variable part: no query, no
     * body, no identifiers or coordinates (spec: no place data on the wire).
     */
    fun make(baseUrl: String, cityId: String): HttpRequest {
        if (cityId.isEmpty() || !cityId.all { it in '0'..'9' }) throw PlaceFileException.InvalidCityId(cityId)
        return HttpRequest("${baseUrl.trimEnd('/')}/v1/places/$cityId.json", "GET", mapOf("Accept" to "application/json"))
    }
}

data class PlaceFileResult(
    val place: PlaceFile,
    val origin: Origin,
    /** generated_at is more than 12 h old: the UI shows the stale label. */
    val isStale: Boolean,
) {
    enum class Origin { NETWORK, CACHE }
}

class PlaceFileService(
    private val baseUrl: String,
    private val http: HttpClient,
    private val cache: PlaceFileCache,
    private val policy: FetchPolicy = FetchPolicy(),
    private val clock: () -> Instant = Instant::now,
) {
    /**
     * Returns the cached place file when the policy allows, otherwise fetches. If the fetch fails
     * and a cached copy exists, the cached copy is returned (the stale label then does its job).
     */
    suspend fun place(cityId: String, trigger: FetchTrigger): PlaceFileResult {
        val request = PlaceFileRequest.make(baseUrl, cityId)
        val now = clock()
        val cached = cache.load(cityId)
        fun result(place: PlaceFile, origin: PlaceFileResult.Origin) =
            PlaceFileResult(place, origin, policy.isStale(place.generatedAt, now))

        if (cached != null && !policy.shouldRefetch(cityId, cached.fetchedAt, now, trigger)) {
            return result(cached.place, PlaceFileResult.Origin.CACHE)
        }

        return try {
            val response = http.send(request)
            if (response.status != 200) throw PlaceFileException.HttpStatus(response.status)
            val place = PlaceFile.decode(response.body.decodeToString())
            if (place.city.id != cityId) throw PlaceFileException.CityMismatch(cityId, place.city.id)
            cache.store(place, now)
            result(place, PlaceFileResult.Origin.NETWORK)
        } catch (e: Exception) {
            if (e is kotlinx.coroutines.CancellationException) throw e
            if (cached != null) result(cached.place, PlaceFileResult.Origin.CACHE) else throw e
        }
    }
}
