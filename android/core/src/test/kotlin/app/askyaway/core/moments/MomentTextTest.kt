package app.askyaway.core.moments

import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/** T074 port: notification text from docs/strings plus the display name (REQ-MOM-002). */
class MomentTextTest {
    private fun catalogue(locale: String): (String, Map<String, String>) -> String? {
        val root = System.getProperty("askyaway.repoRoot") ?: error("askyaway.repoRoot is not set")
        val strings = Json.parseToJsonElement(File(root, "docs/strings/$locale.json").readText()).jsonObject.mapValues { it.value.jsonPrimitive.content }
        return { key, args -> strings[key]?.let { args.entries.fold(it) { text, (n, v) -> text.replace("{$n}", v) } } }
    }

    @Test
    fun firstSnowUsesTheDisplayName() {
        val text = assertNotNull(MomentText.make("first_snow", "Lena", "Kraków", lookup = catalogue("en")))
        assertEquals("First snow in Kraków", text.title)
        assertTrue("snowing near Lena" in text.body, text.body)
    }

    @Test
    fun everyPushTypeHasTextInEnglishAndDutch() {
        for (locale in listOf("en", "nl")) {
            val lookup = catalogue(locale)
            for (type in listOf("first_snow", "heat_wave", "cold_snap", "storm", "earthquake", "hazard_alert", "holiday_tomorrow")) {
                val text = assertNotNull(MomentText.make(type, "Lena", "Kraków", "Wigilia", lookup), "$locale $type")
                assertFalse('{' in text.body)
            }
        }
    }

    @Test
    fun warningsAreStormEarthquakeAndHazardOnly() {
        assertEquals(setOf("storm", "earthquake", "hazard_alert"), MomentText.WARNING_TYPES)
        for (type in listOf("first_snow", "heat_wave", "cold_snap", "holiday_tomorrow")) assertFalse(MomentText.isWarning(type))
    }

    @Test
    fun theWarningNoteIsNeverInTheNotificationText() {
        for (locale in listOf("en", "nl")) {
            val lookup = catalogue(locale)
            val note = assertNotNull(lookup(MomentText.WARNING_NOTE_KEY, emptyMap()), locale)
            for (type in MomentText.WARNING_TYPES) {
                val text = assertNotNull(MomentText.make(type, "Lena", "Kraków", lookup = lookup))
                assertFalse(note in text.title || note in text.body, "$locale $type")
            }
        }
    }

    @Test
    fun unknownTypeOrUnfilledPlaceholderGivesNoText() {
        val lookup = catalogue("en")
        assertNull(MomentText.make("volcano", "Lena", "Kraków", lookup = lookup))
        assertNull(MomentText.make("holiday_tomorrow", "Lena", "Kraków", lookup = lookup), "holiday name missing")
    }
}
