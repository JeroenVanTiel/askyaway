// The moment ledger on disk: one small JSON file next to the places, read and written by the app and
// the background refresh. A damaged file starts a new ledger rather than crashing.
package app.askyaway.core.moments

import app.askyaway.core.placefile.writeAtomically
import java.io.File
import kotlinx.serialization.json.Json

class MomentLedgerFile(directory: File) {
    private val file = File(directory, "moments.json")
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

    fun load(): MomentLedger = runCatching { json.decodeFromString(MomentLedger.serializer(), file.readText()) }.getOrDefault(MomentLedger())

    fun save(ledger: MomentLedger) {
        file.parentFile?.mkdirs()
        writeAtomically(file, json.encodeToString(MomentLedger.serializer(), ledger))
    }
}
