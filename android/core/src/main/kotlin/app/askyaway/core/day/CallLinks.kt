// Call links for a linked contact number: phone and WhatsApp. Port of the Swift CallLinks
// (Android has no FaceTime; the dialer handles video through the phone link).
package app.askyaway.core.day

data class CallLinks(
    val phone: String,
    /** Null when the number has no country code: WhatsApp only opens international numbers. */
    val whatsApp: String?,
) {
    companion object {
        /** Null when the number has no digits. */
        fun from(number: String): CallLinks? {
            val trimmed = number.trim()
            val digits = trimmed.filter { it in '0'..'9' }
            if (digits.isEmpty()) return null
            val international = when {
                trimmed.startsWith("+") -> digits
                digits.startsWith("00") -> digits.drop(2)
                else -> null
            }
            val dial = international?.let { "+$it" } ?: digits
            return CallLinks("tel:$dial", international?.takeIf { it.isNotEmpty() }?.let { "https://wa.me/$it" })
        }
    }
}
