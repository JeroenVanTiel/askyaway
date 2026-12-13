// City index loader and search over the city-index.v1 contract. Port of packages/city-search
// (and of the Swift CitySearch). Takes already-decompressed JSON; no networking.
package app.askyaway.core.citysearch

import app.askyaway.core.sky.SkyLand
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.double
import kotlinx.serialization.json.long

data class CityResult(
    val id: Long,
    val name: String,
    /** Admin region name, null if unknown. */
    val admin1: String?,
    /** ISO 3166 alpha-2 country code. */
    val country: String,
    val lat: Double,
    val lon: Double,
    /** IANA time zone, so callers can show local time. */
    val tz: String,
    val population: Long,
    /** Landscape drawn under the sky. */
    val land: SkyLand = SkyLand.HILLS,
)

sealed class CitySearchException(message: String) : Exception(message) {
    /** The data starts with the gzip magic bytes: decompress it first. */
    class GzippedInput : CitySearchException("city index is gzipped; decompress it first")
    class UnsupportedVersion(val version: Int) : CitySearchException("unsupported city index version $version")
    class Malformed(detail: String) : CitySearchException("malformed city index: $detail")
}

/** Row layout: id, name, search key, country, admin1 idx, lat, lon, tz idx, population, land code. */
private class CityRow(
    val id: Long,
    val name: String,
    val key: ByteArray,
    val country: String,
    val admin1Index: Int?,
    val lat: Double,
    val lon: Double,
    val tzIndex: Int,
    val population: Long,
    val land: SkyLand,
)

class CitySearch(indexJson: ByteArray) {
    private val rows: List<CityRow>
    private val admin1: List<String>
    private val tz: List<String>

    val cityCount: Int get() = rows.size

    init {
        if (indexJson.size >= 2 && indexJson[0] == 0x1f.toByte() && indexJson[1] == 0x8b.toByte()) {
            throw CitySearchException.GzippedInput()
        }
        val root = try {
            Json.parseToJsonElement(indexJson.decodeToString()).jsonObject
        } catch (e: Exception) {
            throw CitySearchException.Malformed(e.message ?: "not JSON")
        }
        try {
            val v = root.getValue("v").jsonPrimitive.int
            if (v != 1) throw CitySearchException.UnsupportedVersion(v)
            tz = root.getValue("tz").jsonArray.map { it.jsonPrimitive.content }
            admin1 = root.getValue("admin1").jsonArray.map { it.jsonPrimitive.content }
            rows = root.getValue("cities").jsonArray.map { row(it.jsonArray) }
        } catch (e: CitySearchException) {
            throw e
        } catch (e: Exception) {
            throw CitySearchException.Malformed(e.message ?: e.toString())
        }
    }

    private fun row(r: JsonArray) = CityRow(
        id = r[0].jsonPrimitive.long,
        name = r[1].jsonPrimitive.content,
        key = r[2].jsonPrimitive.content.encodeToByteArray(),
        country = r[3].jsonPrimitive.content,
        admin1Index = r[4].let { if (it is JsonNull) null else it.jsonPrimitive.int },
        lat = r[5].jsonPrimitive.double,
        lon = r[6].jsonPrimitive.double,
        tzIndex = r[7].jsonPrimitive.int,
        population = r[8].jsonPrimitive.long,
        land = SkyLand.fromCode(r.getOrNull(9)?.let { if (it is JsonNull) null else it.jsonPrimitive.int }),
    )

    /**
     * Ranking (contract x-search): the query is trimmed, folded, and matched as a prefix of any
     * '|' segment of the search key. Cities whose name (first segment) matches rank before cities
     * that only match an alternate name; within each group the index order applies (population
     * descending). An empty query or one containing '|' returns nothing.
     */
    fun search(query: String, limit: Int = DEFAULT_LIMIT): List<CityResult> {
        val folded = foldSearchText(trimLikeJavaScript(query))
        if (folded.isEmpty() || folded.contains('|') || limit <= 0) return emptyList()
        val q = folded.encodeToByteArray()
        val needle = byteArrayOf('|'.code.toByte()) + q

        val byName = ArrayList<CityRow>()
        val byAlternate = ArrayList<CityRow>()
        for (row in rows) {
            if (hasPrefix(row.key, q)) {
                byName.add(row)
                if (byName.size >= limit) break // the top `limit` are all name matches
            } else if (byAlternate.size < limit && contains(row.key, needle)) {
                byAlternate.add(row)
            }
        }
        return (byName + byAlternate).take(limit).map(::result)
    }

    /**
     * A default home city for an IANA time zone (REQ-ONB-001): the zone's namesake city when the
     * index has it ("Europe/Amsterdam" -> Amsterdam), otherwise the most populous city in the zone.
     * Null when no city uses the zone.
     */
    fun largestCity(inTimeZone: String): CityResult? {
        val index = tz.indexOf(inTimeZone)
        if (index < 0) return null
        val namesake = inTimeZone.substringAfterLast('/').replace('_', ' ')
        var best: CityRow? = null
        var named: CityRow? = null
        for (row in rows) {
            if (row.tzIndex != index) continue
            if (best == null || row.population > best.population) best = row
            if (row.name == namesake && (named == null || row.population > named.population)) named = row
        }
        return (named ?: best)?.let(::result)
    }

    private fun result(row: CityRow) = CityResult(
        id = row.id,
        name = row.name,
        admin1 = row.admin1Index?.let { admin1.getOrNull(it) },
        country = row.country,
        lat = row.lat,
        lon = row.lon,
        tz = tz.getOrNull(row.tzIndex) ?: "UTC",
        population = row.population,
        land = row.land,
    )

    companion object {
        const val DEFAULT_LIMIT = 10

        private fun hasPrefix(key: ByteArray, prefix: ByteArray): Boolean {
            if (prefix.size > key.size) return false
            for (i in prefix.indices) if (key[i] != prefix[i]) return false
            return true
        }

        private fun contains(key: ByteArray, needle: ByteArray): Boolean {
            val n = needle.size
            if (n > key.size) return false
            val first = needle[0]
            for (i in 0..key.size - n) {
                if (key[i] != first) continue
                var j = 1
                while (j < n && key[i + j] == needle[j]) j++
                if (j == n) return true
            }
            return false
        }
    }
}
