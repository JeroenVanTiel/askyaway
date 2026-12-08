import Foundation

/// Pseudo-localised strings for RTL layout tests until real translations exist (REQ-LOC-001, T110).
/// Not a translation: Latin letters become Arabic letters (so the text is right-to-left script), and
/// each string grows by about 30% with tatweel, like real Arabic copy often does. {placeholders},
/// digits and punctuation are kept.
enum PseudoLocale {
    private static let letters: [Character: Character] = {
        let latin = Array("abcdefghijklmnopqrstuvwxyz")
        let arabic = Array("ابتثجحخدذرزسشصضطظعغفقكلمنه")
        return Dictionary(uniqueKeysWithValues: zip(latin, arabic))
    }()

    static func arabic(_ text: String) -> String {
        var out = ""
        var inPlaceholder = false
        var count = 0
        for ch in text {
            if ch == "{" { inPlaceholder = true }
            if inPlaceholder {
                out.append(ch)
                if ch == "}" { inPlaceholder = false }
                continue
            }
            if let lower = ch.lowercased().first, let mapped = letters[lower] {
                out.append(mapped)
                count += 1
                if count % 3 == 0 { out.append("\u{0640}") }
            } else {
                out.append(ch)
            }
        }
        return out
    }
}
