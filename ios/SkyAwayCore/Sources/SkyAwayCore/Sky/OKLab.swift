// OKLab colour maths (Bjorn Ottosson matrices), IEEE double precision, Foundation only.
// Port of packages/sky-model/src/oklab.ts. Rounding and clamping follow decision 6 in
// docs/sky-model.md: linear values at or below 0.0031308 (negatives included) use 12.92 * x.
import Foundation

struct Oklab: Equatable {
    var L: Double
    var a: Double
    var b: Double
}

private func srgbToLinear(_ c: Double) -> Double {
    c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
}

private func linearToSrgb(_ x: Double) -> Double {
    x <= 0.0031308 ? 12.92 * x : 1.055 * pow(x, 1 / 2.4) - 0.055
}

/// JS Math.round: floor(v + 0.5).
func roundHalfUp(_ v: Double) -> Double { floor(v + 0.5) }

/// Clamp a 0-1 channel then round_half_up(v * 255).
func toByte(_ v: Double) -> Int { Int(roundHalfUp(min(1, max(0, v)) * 255)) }

private func hexByte(_ hex: [UInt8], _ from: Int) -> Double {
    func nibble(_ c: UInt8) -> Int {
        switch c {
        case 48...57: return Int(c) - 48
        case 65...70: return Int(c) - 55
        case 97...102: return Int(c) - 87
        default: return 0
        }
    }
    return Double(nibble(hex[from]) * 16 + nibble(hex[from + 1]))
}

func hexToOklab(_ hex: String) -> Oklab {
    let h = Array(hex.utf8) // "#RRGGBB"
    let r = srgbToLinear(hexByte(h, 1) / 255)
    let g = srgbToLinear(hexByte(h, 3) / 255)
    let b = srgbToLinear(hexByte(h, 5) / 255)
    let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
    let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
    let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
    return Oklab(
        L: 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
        a: 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s,
        b: 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s
    )
}

private func cube(_ x: Double) -> Double { x * x * x }

func oklabToHex(_ c: Oklab) -> String {
    let l = cube(c.L + 0.3963377774 * c.a + 0.2158037573 * c.b)
    let m = cube(c.L - 0.1055613458 * c.a - 0.0638541728 * c.b)
    let s = cube(c.L - 0.0894841775 * c.a - 1.291485548 * c.b)
    let lin = [
        4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        -0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s,
    ]
    let digits = Array("0123456789ABCDEF")
    var out = "#"
    for x in lin {
        let byte = toByte(linearToSrgb(x))
        out.append(digits[byte / 16])
        out.append(digits[byte % 16])
    }
    return out
}

func lerpOklab(_ p: Oklab, _ q: Oklab, _ t: Double) -> Oklab {
    Oklab(L: p.L + t * (q.L - p.L), a: p.a + t * (q.a - p.a), b: p.b + t * (q.b - p.b))
}

/// Multiply OKLCH chroma by 0.55 (hue unchanged): scale a and b by the same factor.
func desaturate(_ c: Oklab, _ amount: Double = 0.45) -> Oklab { Oklab(L: c.L, a: c.a * (1 - amount), b: c.b * (1 - amount)) }
/// Multiply OKLab L by 0.85.
func darken(_ c: Oklab, _ amount: Double = 0.15) -> Oklab { Oklab(L: c.L * (1 - amount), a: c.a, b: c.b) }
/// Multiply OKLab L by 1.10, clamped to 1.
func lighten(_ c: Oklab) -> Oklab { Oklab(L: min(1, c.L * 1.1), a: c.a, b: c.b) }
