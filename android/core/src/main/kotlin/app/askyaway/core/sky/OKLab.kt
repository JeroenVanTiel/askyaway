// OKLab colour maths (Bjorn Ottosson matrices), IEEE double precision. Port of
// packages/sky-model/src/oklab.ts (via Swift). Rounding and clamping follow decision 6 in
// docs/sky-model.md: linear values at or below 0.0031308 (negatives included) use 12.92 * x.
package app.askyaway.core.sky

import kotlin.math.cbrt
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow

internal data class Oklab(val L: Double, val a: Double, val b: Double)

private fun srgbToLinear(c: Double) = if (c <= 0.04045) c / 12.92 else ((c + 0.055) / 1.055).pow(2.4)

private fun linearToSrgb(x: Double) = if (x <= 0.0031308) 12.92 * x else 1.055 * x.pow(1 / 2.4) - 0.055

/** JS Math.round: floor(v + 0.5). */
internal fun roundHalfUp(v: Double) = floor(v + 0.5)

/** Clamp a 0-1 channel then round_half_up(v * 255). */
internal fun toByte(v: Double) = roundHalfUp(min(1.0, max(0.0, v)) * 255).toInt()

private fun hexByte(hex: String, from: Int) = hex.substring(from, from + 2).toInt(16).toDouble()

internal fun hexToOklab(hex: String): Oklab {
    val r = srgbToLinear(hexByte(hex, 1) / 255)
    val g = srgbToLinear(hexByte(hex, 3) / 255)
    val b = srgbToLinear(hexByte(hex, 5) / 255)
    val l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
    val m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
    val s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
    return Oklab(
        L = 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
        a = 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s,
        b = 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s,
    )
}

private fun cube(x: Double) = x * x * x

private const val HEX_DIGITS = "0123456789ABCDEF"

internal fun oklabToHex(c: Oklab): String {
    val l = cube(c.L + 0.3963377774 * c.a + 0.2158037573 * c.b)
    val m = cube(c.L - 0.1055613458 * c.a - 0.0638541728 * c.b)
    val s = cube(c.L - 0.0894841775 * c.a - 1.291485548 * c.b)
    val lin = doubleArrayOf(
        4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        -0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s,
    )
    val out = StringBuilder("#")
    for (x in lin) {
        val byte = toByte(linearToSrgb(x))
        out.append(HEX_DIGITS[byte / 16]).append(HEX_DIGITS[byte % 16])
    }
    return out.toString()
}

internal fun lerpOklab(p: Oklab, q: Oklab, t: Double) = Oklab(p.L + t * (q.L - p.L), p.a + t * (q.a - p.a), p.b + t * (q.b - p.b))

/** Multiply OKLCH chroma by 0.55 (hue unchanged): scale a and b by the same factor. */
internal fun desaturate(c: Oklab, amount: Double = 0.45) = Oklab(c.L, c.a * (1 - amount), c.b * (1 - amount))

/** Multiply OKLab L by 0.85. */
internal fun darken(c: Oklab, amount: Double = 0.15) = Oklab(c.L * (1 - amount), c.a, c.b)

/** Multiply OKLab L by 1.10, clamped to 1. */
internal fun lighten(c: Oklab) = Oklab(min(1.0, c.L * 1.1), c.a, c.b)
