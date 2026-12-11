// Folding shared by the index builder (search keys) and the search function (queries).
// Port of packages/city-search/src/fold.ts: see tools/city-index/README.md.
import Foundation

// Letters that Unicode decomposition (NFD) does not reduce to ASCII.
private let special: [Unicode.Scalar: String] = [
    "\u{00F8}": "o", // o-slash
    "\u{0111}": "d", // d-stroke
    "\u{00F0}": "d", // eth
    "\u{0142}": "l", // l-stroke
    "\u{0127}": "h", // h-stroke
    "\u{0131}": "i", // dotless i
    "\u{00DF}": "ss", // sharp s
    "\u{00E6}": "ae",
    "\u{0153}": "oe",
    "\u{00FE}": "th", // thorn
]

/// Lower-case, replace special letters, strip combining marks U+0300 to U+036F. Does not trim.
public func foldSearchText(_ text: String) -> String {
    var replaced = String.UnicodeScalarView()
    for scalar in text.lowercased().unicodeScalars {
        if let r = special[scalar] {
            replaced.append(contentsOf: r.unicodeScalars)
        } else {
            replaced.append(scalar)
        }
    }
    var stripped = String.UnicodeScalarView()
    for scalar in String(replaced).decomposedStringWithCanonicalMapping.unicodeScalars
    where !(0x0300...0x036F).contains(scalar.value) {
        stripped.append(scalar)
    }
    return String(stripped).precomposedStringWithCanonicalMapping
}

/// JavaScript `String.prototype.trim` whitespace set, so queries trim exactly like the reference.
func trimLikeJavaScript(_ text: String) -> String {
    func isSpace(_ s: Unicode.Scalar) -> Bool {
        switch s.value {
        case 0x09...0x0D, 0x20, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF:
            return true
        default:
            return false
        }
    }
    var scalars = Array(text.unicodeScalars)
    while let last = scalars.last, isSpace(last) { scalars.removeLast() }
    var start = 0
    while start < scalars.count, isSpace(scalars[start]) { start += 1 }
    var view = String.UnicodeScalarView()
    view.append(contentsOf: scalars[start...])
    return String(view)
}
