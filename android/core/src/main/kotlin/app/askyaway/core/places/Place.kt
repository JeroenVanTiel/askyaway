// A person's place (REQ-PLC-004) and the city it points at. Port of the Swift Place and PlaceCity.
package app.askyaway.core.places

import app.askyaway.core.citysearch.CityResult
import app.askyaway.core.sky.SkyLand
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/**
 * The city a place points at. Kept with the place so the sky and local time render offline before
 * the first place file arrives. Only [id] is ever sent to the network (REQ-PLC-001).
 */
@Serializable
data class PlaceCity(
    val id: String,
    val name: String,
    val admin1: String? = null,
    val country: String,
    val lat: Double,
    val lon: Double,
    /** IANA time zone. */
    val tz: String,
    /** Landscape under the sky, from the city index; null draws hills. */
    val land: SkyLand? = null,
) {
    /** The landscape to draw. */
    val skyLand: SkyLand get() = land ?: SkyLand.HILLS

    /** Seed for the sky's random draws (clouds, stars, city lights): the city id, as on iOS and the web. */
    val skySeed: Long get() = id.toLongOrNull() ?: 1

    companion object {
        fun from(result: CityResult) = PlaceCity(
            id = result.id.toString(), name = result.name, admin1 = result.admin1, country = result.country,
            lat = result.lat, lon = result.lon, tz = result.tz, land = result.land,
        )
    }
}

/**
 * A daily waking window in local wall-clock minutes since midnight (REQ-DAY-002). [end] may be
 * before [start] for a window that crosses midnight.
 */
@Serializable
data class WakingWindow(val start: Int, val end: Int) {
    companion object {
        /** 07:00-23:00, the spec's default (REQ-DAY-002 reference case). */
        val STANDARD = WakingWindow(7 * 60, 23 * 60)
    }
}

/**
 * Display name, city, waking window, order. The photo is a separate file kept by [PlaceStore].
 * Stored only on the device, in the app's own files (included in Android Auto Backup).
 */
@Serializable
data class Place(
    val id: String,
    val name: String,
    val city: PlaceCity,
    /** Per-place waking window; null means "use the default". */
    @SerialName("waking_window") val wakingWindowOverride: WakingWindow? = null,
    val order: Int,
    /** ISO 8601 UTC. */
    @SerialName("created_at") val createdAt: String,
    /** One local notification when the call window opens (REQ-DAY-006). Off by default. */
    @SerialName("awake_reminder") val awakeReminder: Boolean = false,
    /** The one phone number picked from contacts. Null means no contact is linked. */
    @SerialName("call_number") val callNumber: String? = null,
) {
    fun wakingWindow(default: WakingWindow): WakingWindow = wakingWindowOverride ?: default
}
