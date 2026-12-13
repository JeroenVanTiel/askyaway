// Small, locale-independent ISO 8601 helpers. Port of the Swift ISO8601.swift.
package app.askyaway.core.sky

import kotlin.math.floor
import kotlin.math.max

/** Days since 1970-01-01 for a proleptic Gregorian date (Howard Hinnant's algorithm). */
internal fun daysFromCivil(y: Int, m: Int, d: Int): Int {
    val yy = if (m <= 2) y - 1 else y
    val era = (if (yy >= 0) yy else yy - 399) / 400
    val yoe = yy - era * 400
    val doy = (153 * (m + (if (m > 2) -3 else 9)) + 2) / 5 + d - 1
    val doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
    return era * 146097 + doe - 719468
}

internal fun civilFromDays(z0: Int): Triple<Int, Int, Int> {
    val z = z0 + 719468
    val era = (if (z >= 0) z else z - 146096) / 146097
    val doe = z - era * 146097
    val yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
    val doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
    val mp = (5 * doy + 2) / 153
    val d = doy - (153 * mp + 2) / 5 + 1
    val m = if (mp < 10) mp + 3 else mp - 9
    return Triple(yoe + era * 400 + (if (m <= 2) 1 else 0), m, d)
}

/** Parses `yyyy-MM-ddTHH:mm:ss[.fff](Z|+HH:MM|-HH:MM)` to Unix milliseconds; null if malformed. */
fun parseISO8601Millis(s: String): Double? {
    val c = s.encodeToByteArray()
    fun num(from: Int, len: Int): Int? {
        if (from + len > c.size) return null
        var v = 0
        for (i in from until from + len) {
            if (c[i] < 48 || c[i] > 57) return null
            v = v * 10 + (c[i] - 48)
        }
        return v
    }
    if (c.size < 20 || c[4] != '-'.code.toByte() || c[7] != '-'.code.toByte() ||
        (c[10] != 'T'.code.toByte() && c[10] != ' '.code.toByte()) ||
        c[13] != ':'.code.toByte() || c[16] != ':'.code.toByte()
    ) return null
    val y = num(0, 4) ?: return null
    val mo = num(5, 2) ?: return null
    val d = num(8, 2) ?: return null
    val h = num(11, 2) ?: return null
    val mi = num(14, 2) ?: return null
    val sec = num(17, 2) ?: return null
    if (mo !in 1..12 || d !in 1..31 || h >= 24 || mi >= 60 || sec >= 61) return null
    var i = 19
    var millis = 0.0
    if (i < c.size && c[i] == '.'.code.toByte()) {
        i += 1
        var scale = 100.0
        var any = false
        while (i < c.size && c[i] >= 48 && c[i] <= 57) {
            millis += (c[i] - 48) * scale
            scale /= 10
            i += 1
            any = true
        }
        if (!any) return null
        millis = floor(millis)
    }
    var offsetMin = 0
    if (i < c.size && (c[i] == 'Z'.code.toByte() || c[i] == 'z'.code.toByte())) {
        i += 1
    } else if (i + 6 == c.size && (c[i] == '+'.code.toByte() || c[i] == '-'.code.toByte()) && c[i + 3] == ':'.code.toByte()) {
        val oh = num(i + 1, 2) ?: return null
        val om = num(i + 4, 2) ?: return null
        offsetMin = (oh * 60 + om) * (if (c[i] == '-'.code.toByte()) -1 else 1)
        i += 6
    } else {
        return null
    }
    if (i != c.size) return null
    val days = daysFromCivil(y, mo, d).toDouble()
    return days * 86_400_000 + h * 3_600_000.0 + mi * 60_000.0 + sec * 1000.0 + millis - offsetMin * 60_000.0
}

/** `yyyy-MM-ddTHH:mm:ssZ` for whole-second Unix milliseconds (milliseconds are appended when non-zero). */
fun formatISO8601Seconds(ms: Double): String {
    val total = floor(ms).toLong()
    var days = total / 86_400_000
    var rem = total % 86_400_000
    if (rem < 0) { rem += 86_400_000; days -= 1 }
    val (y, m, d) = civilFromDays(days.toInt())
    val h = rem / 3_600_000
    val mi = (rem % 3_600_000) / 60_000
    val s = (rem % 60_000) / 1000
    val frac = rem % 1000
    fun p(v: Long, w: Int): String { val t = v.toString(); return "0".repeat(max(0, w - t.length)) + t }
    val base = "${p(y.toLong(), 4)}-${p(m.toLong(), 2)}-${p(d.toLong(), 2)}T${p(h, 2)}:${p(mi, 2)}:${p(s, 2)}"
    return if (frac == 0L) base + "Z" else base + "." + p(frac, 3) + "Z"
}
