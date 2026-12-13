// What the sky card shows (REQ-MOM-005, UI example 4). Port of the Swift SkyCardModel. The headline
// uses the display name on the screen only; the card image and the share payload never contain it.
package app.askyaway.core.moments

import app.askyaway.core.panel.SkyPanelModel
import app.askyaway.core.panel.TemperatureFormat
import app.askyaway.core.panel.TemperatureUnit
import app.askyaway.core.panel.clock
import app.askyaway.core.placefile.PlaceFile
import app.askyaway.core.placefile.PlaceSky
import app.askyaway.core.placefile.WeatherSummary
import app.askyaway.core.places.Place
import app.askyaway.core.sky.SkyExpected
import app.askyaway.core.sky.SkyLand
import java.time.Instant
import java.time.ZoneId

data class SkyCardModel(
    val cityId: String,
    val cityName: String,
    val localTime: String,
    val temperature: String?,
    val sky: SkyExpected,
    /** "It has started snowing near Lena." (on screen only). */
    val headline: String,
    /** "First snow in Kraków". */
    val detail: String?,
    /** Big title on the card, "First snow". */
    val cardTitle: String?,
    val signature: String?,
    val defaultLine: String,
    /** REQ-MOM-006: the information-only note on storm, earthquake and hazard_alert cards. */
    val warningNote: String?,
    val land: SkyLand,
    val seed: Long,
    /** False for Send this sky (REQ-DAY-008): no "A moment" eyebrow. */
    val isMoment: Boolean = true,
) {
    /** Every string drawn into the shared image. */
    fun imageTexts(message: String): List<String> =
        listOfNotNull(cityName, localTime, temperature, cardTitle, message, warningNote, signature).filter { it.isNotEmpty() }

    /** `<site>/s/<city_id>` and nothing else. */
    fun shareUrl(siteBase: String): String = "${siteBase.trimEnd('/')}/s/$cityId"

    /** The text that goes to the messenger: the user's line, then the link. */
    fun shareText(message: String, siteBase: String): String {
        val line = message.trim()
        return if (line.isEmpty()) shareUrl(siteBase) else "$line\n${shareUrl(siteBase)}"
    }

    companion object {
        /** The longest message line; the card has room for one line of text. */
        const val MAX_LINE = 120

        fun make(
            type: String, place: Place, file: PlaceFile?, now: Instant, unit: TemperatureUnit,
            lookup: (String, Map<String, String>) -> String?,
        ): SkyCardModel {
            val city = place.city
            val args = mapOf("name" to place.name, "city" to city.name)
            val sky = file?.let { runCatching { PlaceSky.sky(it, now) }.getOrNull() } ?: PlaceSky.clearSky(city, now)
            return SkyCardModel(
                cityId = city.id, cityName = city.name, localTime = clock(now, ZoneId.of(city.tz)),
                temperature = file?.let { TemperatureFormat.string(SkyPanelModel.currentTemperature(it, now), unit) },
                sky = sky,
                headline = lookup(MomentText.bodyKey(type), args) ?: "",
                detail = lookup(MomentText.titleKey(type), args)?.takeUnless { '{' in it },
                cardTitle = lookup("card.title.$type", emptyMap()),
                signature = lookup("card.signature", emptyMap()),
                defaultLine = lookup("card.default_line", emptyMap()) ?: "",
                warningNote = if (MomentText.isWarning(type)) lookup(MomentText.WARNING_NOTE_KEY, emptyMap()) else null,
                land = city.skyLand, seed = city.skySeed,
            )
        }

        /** Send this sky (REQ-DAY-008): the place's current sky, titled with the weather summary, without a moment. */
        fun now(
            place: Place, file: PlaceFile?, now: Instant, unit: TemperatureUnit,
            lookup: (String, Map<String, String>) -> String?,
        ): SkyCardModel {
            val city = place.city
            val sky = file?.let { runCatching { PlaceSky.sky(it, now) }.getOrNull() } ?: PlaceSky.clearSky(city, now)
            return SkyCardModel(
                cityId = city.id, cityName = city.name, localTime = clock(now, ZoneId.of(city.tz)),
                temperature = file?.let { TemperatureFormat.string(SkyPanelModel.currentTemperature(it, now), unit) },
                sky = sky,
                headline = lookup("card.headline.now", mapOf("name" to place.name)) ?: "",
                detail = null,
                cardTitle = file?.let { lookup(WeatherSummary.key(it, now, sky), emptyMap()) },
                signature = lookup("card.signature", emptyMap()),
                defaultLine = lookup("card.default_line", emptyMap()) ?: "",
                warningNote = null,
                land = city.skyLand, seed = city.skySeed,
                isMoment = false,
            )
        }
    }
}
