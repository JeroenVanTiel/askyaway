// Folding shared by the index builder (search keys) and the search function (queries).
// Port of packages/city-search/src/fold.ts: see tools/city-index/README.md.
package app.askyaway.core.citysearch

import java.text.Normalizer

// Letters that Unicode decomposition (NFD) does not reduce to ASCII.
private val special: Map<Int, String> = mapOf(
    0x00F8 to "o", // o-slash
    0x0111 to "d", // d-stroke
    0x00F0 to "d", // eth
    0x0142 to "l", // l-stroke
    0x0127 to "h", // h-stroke
    0x0131 to "i", // dotless i
    0x00DF to "ss", // sharp s
    0x00E6 to "ae",
    0x0153 to "oe",
    0x00FE to "th", // thorn
)

/** Lower-case, replace special letters, strip combining marks U+0300 to U+036F. Does not trim. */
fun foldSearchText(text: String): String {
    val replaced = StringBuilder()
    text.lowercase().codePoints().forEach { cp ->
        val r = special[cp]
        if (r != null) replaced.append(r) else replaced.appendCodePoint(cp)
    }
    val stripped = StringBuilder()
    Normalizer.normalize(replaced, Normalizer.Form.NFD).codePoints().forEach { cp ->
        if (cp !in 0x0300..0x036F) stripped.appendCodePoint(cp)
    }
    return Normalizer.normalize(stripped, Normalizer.Form.NFC)
}

/** JavaScript `String.prototype.trim` whitespace set, so queries trim exactly like the reference. */
internal fun trimLikeJavaScript(text: String): String {
    fun isSpace(cp: Int) = cp in 0x09..0x0D || cp == 0x20 || cp == 0xA0 || cp == 0x1680 ||
        cp in 0x2000..0x200A || cp == 0x2028 || cp == 0x2029 || cp == 0x202F || cp == 0x205F ||
        cp == 0x3000 || cp == 0xFEFF
    val cps = text.codePoints().toArray()
    var start = 0
    var end = cps.size
    while (end > start && isSpace(cps[end - 1])) end--
    while (start < end && isSpace(cps[start])) start++
    return String(cps, start, end - start)
}
