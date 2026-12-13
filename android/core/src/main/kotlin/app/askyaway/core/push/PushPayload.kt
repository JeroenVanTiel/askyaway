// push-payload.v1 (schemas/push-payload.v1.schema.json): an FCM data-only message to topic
// city_<city_id>. It carries no text; the client builds the notification (REQ-MOM-002).
// Port of the Swift PushPayload.
package app.askyaway.core.push

import app.askyaway.core.moments.MomentSeverity

data class PushPayload(val cityId: String, val momentId: String, val type: String, val severity: MomentSeverity) {
    sealed class Invalid(message: String) : Exception(message) {
        data class Missing(val key: String) : Invalid("missing $key")
        data class UnknownField(val key: String) : Invalid("unknown field $key")
        data class BadValue(val key: String) : Invalid("bad value for $key")
    }

    val topic: String get() = topic(cityId)

    companion object {
        val FIELDS = setOf("v", "city_id", "moment_id", "type", "severity")
        val TYPES = setOf("first_snow", "heat_wave", "cold_snap", "storm", "earthquake", "hazard_alert", "holiday_tomorrow")

        fun topic(cityId: String) = "city_$cityId"

        /** Strict: exactly the contract fields, every value valid. */
        fun parse(data: Map<String, String>): PushPayload {
            data.keys.sorted().firstOrNull { it !in FIELDS }?.let { throw Invalid.UnknownField(it) }
            fun value(key: String) = data[key] ?: throw Invalid.Missing(key)
            if (value("v") != "1") throw Invalid.BadValue("v")
            val city = value("city_id")
            if (city.isEmpty() || !city.all { it in '0'..'9' }) throw Invalid.BadValue("city_id")
            val moment = value("moment_id")
            if (moment.codePointCount(0, moment.length) !in 1..64) throw Invalid.BadValue("moment_id")
            val type = value("type")
            if (type !in TYPES) throw Invalid.BadValue("type")
            val severity = MomentSeverity.fromWire(value("severity")) ?: throw Invalid.BadValue("severity")
            return PushPayload(city, moment, type, severity)
        }

        /**
         * From an FCM `RemoteMessage.data` map: drops transport keys (from, collapse_key, gcm.*,
         * google.*, fcm_options, message_type), then parses strictly.
         */
        fun fromMessageData(data: Map<String, String>): PushPayload = parse(data.filterKeys { !isTransportKey(it) })

        internal fun isTransportKey(key: String) =
            key in setOf("aps", "from", "collapse_key", "fcm_options", "message_type") || key.startsWith("gcm.") || key.startsWith("google.")
    }
}
