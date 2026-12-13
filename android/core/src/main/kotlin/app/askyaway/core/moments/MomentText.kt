// Local notification text for a moment (REQ-MOM-002): built on the device from docs/strings and the
// place's display name. The push payload carries no text. Port of the Swift MomentText.
package app.askyaway.core.moments

data class MomentText(val title: String, val body: String) {
    companion object {
        fun titleKey(type: String) = "moment.$type.title"
        fun bodyKey(type: String) = "moment.$type.body"

        /**
         * REQ-MOM-006: moments that relay an official warning or an earthquake. Their sky card carries
         * [WARNING_NOTE_KEY]; the notification text never does.
         */
        val WARNING_TYPES = setOf("storm", "earthquake", "hazard_alert")
        const val WARNING_NOTE_KEY = "moment.warning_note"
        fun isWarning(type: String) = type in WARNING_TYPES

        /**
         * @param lookup catalogue lookup returning null for an unknown key (so no raw key is shown).
         * @param name the place's display name; it never leaves the device.
         * @param city the city's display name.
         * @param holiday the holiday name for holiday_tomorrow.
         * @return null when the catalogue has no text for this type.
         */
        fun make(type: String, name: String, city: String, holiday: String? = null, lookup: (String, Map<String, String>) -> String?): MomentText? {
            val args = buildMap {
                put("name", name)
                put("city", city)
                if (holiday != null) put("holiday", holiday)
            }
            val title = lookup(titleKey(type), args) ?: return null
            val body = lookup(bodyKey(type), args) ?: return null
            if ('{' in title || '{' in body) return null // a placeholder we could not fill
            return MomentText(title, body)
        }
    }
}
