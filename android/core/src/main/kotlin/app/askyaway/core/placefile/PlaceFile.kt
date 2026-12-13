// Models for place-file.v1 (schemas/place-file.v1.schema.json). Port of the Swift PlaceFile.
// Wire strings are kept as strings; `generated_at` is checked on decode and exposed as an Instant.
@file:OptIn(ExperimentalSerializationApi::class)

package app.askyaway.core.placefile

import app.askyaway.core.sky.formatISO8601Seconds
import app.askyaway.core.sky.parseISO8601Millis
import java.time.Instant
import kotlinx.serialization.EncodeDefault
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement

@Serializable
data class PlaceFile(
    val v: Int,
    val city: City,
    @SerialName("generated_at") val generatedAtUtc: String,
    val source: String? = null,
    val now: Current,
    val hourly: List<Hour>,
    val sun: List<SunDay>,
    val days: List<Day>,
    val moments: List<Moment>,
    val attribution: List<String>? = null,
) {
    @Serializable
    data class City(
        /** GeoNames id as a string of digits. */
        val id: String,
        val name: String,
        val country: String,
        val admin1: String? = null,
        val lat: Double,
        val lon: Double,
        val tz: String,
    )

    @Serializable
    data class Current(
        @SerialName("temp_c") val tempC: Double,
        @SerialName("wmo_code") val wmoCode: Int,
        @SerialName("cloud_cover") val cloudCover: Int,
        @SerialName("precip_mm") val precipMm: Double? = null,
        @SerialName("snowfall_cm") val snowfallCm: Double? = null,
        @SerialName("wind_gust_kmh") val windGustKmh: Double? = null,
        @SerialName("is_day") val isDay: Boolean,
        @SerialName("summary_key") val summaryKey: String,
    )

    @Serializable
    data class Hour(
        /** ISO 8601 UTC. */
        val t: String,
        @SerialName("temp_c") val tempC: Double,
        @SerialName("wmo_code") val wmoCode: Int,
        @SerialName("cloud_cover") val cloudCover: Int,
        @SerialName("precip_mm") val precipMm: Double,
        @SerialName("snowfall_cm") val snowfallCm: Double? = null,
    )

    @Serializable
    data class SunDay(
        /** Local date, yyyy-MM-dd. */
        val date: String,
        /** Explicit null during polar day or night. */
        @EncodeDefault val sunrise: String? = null,
        @EncodeDefault val sunset: String? = null,
        /** "day", "night" or null. */
        val polar: String? = null,
    )

    @Serializable
    data class Day(
        val date: String,
        /** "public_holiday" or "important_day". */
        val kind: String,
        @SerialName("name_key") val nameKey: String,
        @SerialName("name_local") val nameLocal: String? = null,
        @SerialName("name_en") val nameEn: String? = null,
    )

    @Serializable
    data class Moment(
        val id: String,
        /** first_snow, heat_wave, cold_snap, storm, earthquake, hazard_alert, holiday_tomorrow. */
        val type: String,
        /** "normal" or "severe". */
        val severity: String,
        val at: String,
        /** The open `data` object; JsonElement keeps numbers, booleans and nulls apart. */
        val data: Map<String, JsonElement>? = null,
    )

    val generatedAt: Instant get() = Instant.ofEpochMilli(parseISO8601Millis(generatedAtUtc)!!.toLong())

    fun encode(): String = json.encodeToString(serializer(), this)

    companion object {
        /** Unknown keys are ignored, so a newer server can add fields without breaking old apps. */
        val json = Json { ignoreUnknownKeys = true }

        /** Decodes and checks a place file; throws [PlaceFileException.Malformed] when it is not valid v1. */
        fun decode(text: String): PlaceFile {
            val file = try {
                json.decodeFromString(serializer(), text)
            } catch (e: Exception) {
                throw PlaceFileException.Malformed(e.message ?: "not a place file")
            }
            if (file.v != 1) throw PlaceFileException.Malformed("unsupported place file version ${file.v}")
            if (parseISO8601Millis(file.generatedAtUtc) == null) {
                throw PlaceFileException.Malformed("invalid generated_at ${file.generatedAtUtc}")
            }
            return file
        }

        internal fun stamp(at: Instant): String = formatISO8601Seconds(at.toEpochMilli().toDouble())
    }
}
