package app.askyaway.core.settings

import app.askyaway.core.panel.TemperatureUnit
import app.askyaway.core.places.PlaceCity
import app.askyaway.core.places.WakingWindow
import java.io.File
import java.nio.file.Files
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class AppSettingsTest {
    private fun dir(): File = Files.createTempDirectory("settings").toFile()

    @Test
    fun defaultsWithoutAFile() {
        assertEquals(Settings(), AppSettings(dir()).load())
        assertEquals(TemperatureUnit.CELSIUS, Settings().temperatureUnit)
        assertEquals(WakingWindow.STANDARD, Settings().defaultWakingWindow)
    }

    @Test
    fun updatesPersist() {
        val d = dir()
        val city = PlaceCity("2759794", "Amsterdam", "North Holland", "NL", 52.374, 4.8897, "Europe/Amsterdam")
        AppSettings(d).update { it.copy(temperatureUnit = TemperatureUnit.FAHRENHEIT, homeCity = city, widgetPromptSeen = true) }
        val s = AppSettings(d).load()
        assertEquals(TemperatureUnit.FAHRENHEIT, s.temperatureUnit)
        assertEquals(city, s.homeCity)
        assertTrue(s.widgetPromptSeen)
        assertTrue("\"temperature_unit\": \"fahrenheit\"" in File(d, "settings.json").readText().replace(":\"", ": \""))
    }

    @Test
    fun corruptFileFallsBackToDefaults() {
        val d = dir()
        File(d, "settings.json").writeText("{not json")
        assertEquals(Settings(), AppSettings(d).load())
    }
}
