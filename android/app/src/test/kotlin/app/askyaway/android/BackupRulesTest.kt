package app.askyaway.android

import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.jupiter.api.Test
import kotlin.test.assertEquals
import androidx.compose.ui.graphics.toArgb
import org.w3c.dom.Element

/** REQ-PLC-004: places and photos are in the OS backup; nothing else of ours is. */
class BackupRulesTest {
    private fun includes(name: String, parent: String? = null): List<String> {
        val doc = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(File("src/main/res/xml/$name"))
        val nodes = doc.getElementsByTagName("include")
        return (0 until nodes.length).map { nodes.item(it) as Element }
            .filter { parent == null || (it.parentNode as Element).tagName == parent }
            .map { "${it.getAttribute("domain")}:${it.getAttribute("path")}" }
    }

    private val expected = listOf("file:places.json", "file:place-photos/")

    @Test
    fun cloudBackupAndTransferHoldOnlyPlacesAndPhotos() {
        assertEquals(expected, includes("data_extraction_rules.xml", "cloud-backup"))
        assertEquals(expected, includes("data_extraction_rules.xml", "device-transfer"))
    }

    @Test
    fun legacyBackupMatches() {
        assertEquals(expected, includes("backup_rules.xml"))
    }

    @Test
    fun parseHexReadsTheSkyModelColours() {
        assertEquals(0xFF2069BC.toInt(), parseHex("#2069BC").toArgb())
    }
}
