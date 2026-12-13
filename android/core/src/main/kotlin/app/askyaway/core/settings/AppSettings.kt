// User settings (REQ-SET-001), shared by the app and the widget: one small JSON file in the app's
// files dir, so it is part of Android Auto Backup only if the backup rules list it (they do not).
package app.askyaway.core.settings

import app.askyaway.core.panel.TemperatureUnit
import app.askyaway.core.placefile.writeAtomically
import app.askyaway.core.places.PlaceCity
import app.askyaway.core.places.WakingWindow
import java.io.File
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

@Serializable
data class Settings(
    /** °C by default (REQ-SKY-001). */
    @SerialName("temperature_unit") val temperatureUnit: TemperatureUnit = TemperatureUnit.CELSIUS,
    @SerialName("default_waking_window") val defaultWakingWindow: WakingWindow = WakingWindow.STANDARD,
    /** The user's home city; null until chosen or derived from the time zone (REQ-ONB-001). */
    @SerialName("home_city") val homeCity: PlaceCity? = null,
    /** The widget explainer after the first place (REQ-ONB-002) was seen. */
    @SerialName("widget_prompt_seen") val widgetPromptSeen: Boolean = false,
    /** Notification types switched off in Settings; every type is on by default (REQ-SET-001). */
    @SerialName("notify_off") val notifyOff: Set<String> = emptySet(),
    /** The notification permission was asked once (REQ-MOM-004); after that Settings can say it is off. */
    @SerialName("notify_asked") val notifyAsked: Boolean = false,
) {
    fun notifies(type: String): Boolean = type !in notifyOff

    companion object {
        /** Moment types from place-file.v1 `moments[].type`, then the local reminders, in Settings order. */
        val NOTIFY_TYPES = listOf(
            "first_snow", "heat_wave", "cold_snap", "storm", "earthquake", "hazard_alert",
            "holiday_tomorrow", "important_day", "offset_change",
        )
    }
}

class AppSettings(directory: File) {
    private val file = File(directory, "settings.json")
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

    /** Defaults when the file is missing or unreadable: settings are never worth a crash. */
    fun load(): Settings = runCatching { json.decodeFromString(Settings.serializer(), file.readText()) }.getOrDefault(Settings())

    fun update(change: (Settings) -> Settings): Settings {
        val next = change(load())
        file.parentFile?.mkdirs()
        writeAtomically(file, json.encodeToString(Settings.serializer(), next))
        return next
    }
}
