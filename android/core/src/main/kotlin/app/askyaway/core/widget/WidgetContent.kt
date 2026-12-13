// What a home-screen widget shows at one moment (REQ-SKY-003, NFR-006): port of the iOS WidgetTimeline
// frame and WidgetContent. Android has no timeline: a WorkManager job redraws the widget every 15 minutes
// from the cached place file, and the clock is a TextClock that ticks on its own, so only the frame
// at "now" is needed. Pure code with the clock and the catalogue injected, so it can be tested.
package app.askyaway.core.widget

import app.askyaway.core.panel.TemperatureFormat
import app.askyaway.core.panel.TemperatureUnit
import app.askyaway.core.placefile.PlaceFile
import app.askyaway.core.placefile.PlaceSky
import app.askyaway.core.placefile.WeatherSummary
import app.askyaway.core.places.PlaceCity
import app.askyaway.core.sky.SkyExpected
import app.askyaway.core.sky.SkyLand
import app.askyaway.core.sky.parseISO8601Millis
import java.time.Duration
import java.time.Instant
import java.time.ZoneId

/** A moment shown as the status line (`moment.<type>.title`). */
data class WidgetMoment(val key: String, val args: Map<String, String>)

/** The place a widget shows, from the on-device store (the name never leaves the device). */
data class WidgetPlace(val id: String, val name: String, val city: PlaceCity)

data class WidgetContent(
    /** Null is the empty state: no place yet. */
    val place: WidgetPlace?,
    val sky: SkyExpected,
    val land: SkyLand,
    val seed: Long,
    val temperature: String?,
    /** Medium status line: a recent moment, else the weather summary. */
    val statusLine: String?,
    /** IANA zone of the clock; the device zone in the empty state. */
    val zone: String,
    /** "Add someone in A Sky Away" in the empty state, else null. */
    val emptyText: String?,
    /** "Mama, Cebu City, 23:40, 27°, Light rain tonight" (NFR-005); the empty text when empty. */
    val accessibilityLabel: String,
)

object WidgetModel {
    /** How long a moment stays the status line after it happened. */
    val momentWindow: Duration = Duration.ofHours(24)

    /**
     * The latest moment within [momentWindow] before [at] whose title the catalogue has
     * (holiday_tomorrow needs a holiday name the moment data does not promise).
     */
    fun moment(file: PlaceFile, city: String, at: Instant, has: (String) -> Boolean): WidgetMoment? {
        val now = at.toEpochMilli().toDouble()
        val latest = file.moments.mapNotNull { m ->
            val t = parseISO8601Millis(m.at) ?: return@mapNotNull null
            if (m.type == "holiday_tomorrow" || t > now || now - t >= momentWindow.toMillis()) null else t to m
        }.maxByOrNull { it.first }?.second ?: return null
        val key = "moment.${latest.type}.title"
        return if (has(key)) WidgetMoment(key, mapOf("city" to city)) else null
    }

    /**
     * @param home the user's home city, for the empty-state sky; null uses the equator at the
     *   device zone's longitude.
     * @param lookup catalogue lookup returning null for an unknown key.
     * @param time "HH:mm" at [now] in a zone, for the spoken label.
     */
    fun content(
        place: WidgetPlace?, file: PlaceFile?, now: Instant, unit: TemperatureUnit, home: PlaceCity?, deviceZone: ZoneId,
        lookup: (String, Map<String, String>) -> String?, time: (Instant, ZoneId) -> String,
    ): WidgetContent {
        if (place == null) {
            val city = home ?: PlaceCity(
                id = "", name = "", country = "", lat = 0.0,
                lon = deviceZone.rules.getOffset(now).totalSeconds / 240.0, tz = deviceZone.id,
            )
            // The brand with no-break spaces, so a wrapped line never splits it ("in A / Sky Away").
            val brand = lookup("web.brand", emptyMap())?.replace(' ', '\u00A0') ?: ""
            val empty = lookup("widget.empty", mapOf("app" to brand)) ?: ""
            return WidgetContent(
                place = null, sky = PlaceSky.clearSky(city, now), land = city.skyLand, seed = city.skySeed,
                temperature = null, statusLine = null, zone = deviceZone.id, emptyText = empty, accessibilityLabel = empty,
            )
        }
        val city = place.city
        val sky = file?.let { runCatching { PlaceSky.sky(it, now) }.getOrNull() } ?: PlaceSky.clearSky(city, now)
        val tempC = file?.let { PlaceSky.nearestHour(it, now)?.tempC ?: it.now.tempC }
        val temperature = tempC?.let { TemperatureFormat.string(it, unit) }
        val summary = file?.let { WeatherSummary.key(it, now, sky) }?.let { lookup(it, emptyMap()) }
        val moment = file?.let { moment(it, city.name, now) { key -> lookup(key, emptyMap()) != null } }
        val status = moment?.let { lookup(it.key, it.args) } ?: summary
        val card = lookup(
            "web.card.label",
            mapOf("city" to city.name, "time" to time(now, ZoneId.of(city.tz)), "temp" to (temperature ?: ""), "summary" to (status ?: "")),
        ) ?: city.name
        return WidgetContent(
            place = place, sky = sky, land = city.skyLand, seed = city.skySeed, temperature = temperature,
            statusLine = status, zone = city.tz, emptyText = null, accessibilityLabel = "${place.name}, $card",
        )
    }
}
