package app.askyaway.core.push

import app.askyaway.core.moments.MomentSeverity
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/** T075 port: push-payload.v1 parsing; unknown fields rejected (REQ-MOM-002). */
class PushPayloadTest {
    private val valid = mapOf(
        "v" to "1", "city_id" to "3094802", "moment_id" to "first_snow-3094802-20261129",
        "type" to "first_snow", "severity" to "normal",
    )

    @Test
    fun parsesTheFiveContractFields() {
        val p = PushPayload.parse(valid)
        assertEquals(PushPayload("3094802", "first_snow-3094802-20261129", "first_snow", MomentSeverity.NORMAL), p)
        assertEquals("city_3094802", p.topic)
    }

    @Test
    fun rejectsUnknownFields() {
        assertEquals(PushPayload.Invalid.UnknownField("name"), assertFailsWith<PushPayload.Invalid> { PushPayload.parse(valid + ("name" to "Lena")) })
    }

    @Test
    fun rejectsMissingOrInvalidValues() {
        for ((key, value) in listOf(
            "v" to "2", "city_id" to "12a", "moment_id" to "", "moment_id" to "x".repeat(65),
            "type" to "volcano", "type" to "important_day", "severity" to "high",
        )) {
            assertFailsWith<PushPayload.Invalid>("$key=$value") { PushPayload.parse(valid + (key to value)) }
        }
        assertEquals(PushPayload.Invalid.Missing("severity"), assertFailsWith<PushPayload.Invalid> { PushPayload.parse(valid - "severity") })
    }

    /** FCM message data may carry transport keys (from, gcm.*, google.*); only those are ignored. */
    @Test
    fun messageDataIgnoresTransportKeysOnly() {
        val info = valid + mapOf("gcm.message_id" to "123", "google.c.sender.id" to "456", "from" to "/topics/city_3094802")
        assertEquals("3094802", PushPayload.fromMessageData(info).cityId)
        assertFailsWith<PushPayload.Invalid> { PushPayload.fromMessageData(info + ("display_name" to "Lena")) }
    }

    @Test
    fun enumsMatchTheSchema() {
        val root = System.getProperty("askyaway.repoRoot") ?: error("askyaway.repoRoot is not set")
        val schema = Json.parseToJsonElement(File(root, "schemas/push-payload.v1.schema.json").readText()).jsonObject
        val props = schema.getValue("properties").jsonObject
        assertEquals(PushPayload.TYPES, props.getValue("type").jsonObject.getValue("enum").jsonArray.map { it.jsonPrimitive.content }.toSet())
        assertEquals(PushPayload.FIELDS, props.keys)
    }
}
