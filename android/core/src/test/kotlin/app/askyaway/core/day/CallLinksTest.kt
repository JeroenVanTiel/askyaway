package app.askyaway.core.day

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull

class CallLinksTest {
    @Test
    fun internationalNumber() {
        val links = assertNotNull(CallLinks.from("+63 917 555 0142"))
        assertEquals("tel:+639175550142", links.phone)
        assertEquals("https://wa.me/639175550142", links.whatsApp)
    }

    @Test
    fun doubleZeroPrefixCountsAsInternational() {
        val links = assertNotNull(CallLinks.from("0031 (6) 12-34-56-78"))
        assertEquals("tel:+31612345678", links.phone)
        assertEquals("https://wa.me/31612345678", links.whatsApp)
    }

    @Test
    fun localNumberHasNoWhatsApp() {
        val links = assertNotNull(CallLinks.from("06 1234 5678"))
        assertEquals("tel:0612345678", links.phone)
        assertNull(links.whatsApp)
    }

    @Test
    fun noDigits() {
        assertNull(CallLinks.from(" "))
        assertNull(CallLinks.from("+"))
    }
}
