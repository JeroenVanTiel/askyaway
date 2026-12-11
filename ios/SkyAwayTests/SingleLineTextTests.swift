import XCTest
import UIKit

/// Measures every slot in docs/qa/single-line.v1.json with the system font (SF Pro) at the
/// default text size, in every locale, and reports what does not fit on one line on a 375 pt
/// iPhone. tools/check-single-line.ts gives the same report on Windows, estimated with Inter.
///
/// It reports only: what is left wraps on purpose (long holiday names, the widget tip title). Set
/// SINGLE_LINE_STRICT=1 in the scheme's environment to make any overflow fail the test.
final class SingleLineTextTests: XCTestCase {
    struct Reserve: Decodable { var keys: [String]?; var literals: [String]?; var size: CGFloat; var weight: Int; var extra: CGFloat }
    struct Slot: Decodable {
        var id: String; var keys: [String]?; var exclude: [String]?; var literals: [String: [String]]?
        var join: Bool?; var upper: Bool?; var size: CGFloat; var weight: Int; var width: CGFloat; var reserve: Reserve?
        var scale: CGFloat?
    }
    struct Manifest: Decodable { var args: [String: [String: String]]; var slots: [Slot] }

    private func font(_ size: CGFloat, _ weight: Int) -> UIFont {
        let w: UIFont.Weight = [400: .regular, 500: .medium, 600: .semibold, 700: .bold][weight] ?? .regular
        return .systemFont(ofSize: size, weight: w)
    }

    private func width(_ text: String, _ size: CGFloat, _ weight: Int) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font(size, weight)]).width)
    }

    /// Same matching as tools/check-single-line.ts: `*` matches any run of characters.
    static func expand(_ patterns: [String], exclude: [String], in keys: [String]) -> [String] {
        let regexes = patterns.map { p in
            try! NSRegularExpression(pattern: "^" + p.split(separator: "*", omittingEmptySubsequences: false)
                .map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: ".*") + "$")
        }
        return keys.filter { k in
            !exclude.contains(k) && regexes.contains { $0.firstMatch(in: k, range: NSRange(k.startIndex..., in: k)) != nil }
        }
    }

    private func fill(_ text: String, _ args: [String: String]) -> String {
        args.reduce(text) { $0.replacingOccurrences(of: "{\($1.key)}", with: $1.value) }
    }

    /// Catalogue keys in file order (JSONSerialization loses it, so read them off the raw text).
    private func orderedKeys(_ data: Data) -> [String] {
        let text = String(decoding: data, as: UTF8.self)
        let re = try! NSRegularExpression(pattern: "^\\s*\"([^\"]+)\"\\s*:", options: .anchorsMatchLines)
        return re.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range(at: 1), in: text).map { String(text[$0]) } }
    }

    func testAppTextFitsOnOneLine() throws {
        let manifest = try JSONDecoder().decode(Manifest.self, from: TestRepo.data("docs/qa/single-line.v1.json"))
        var over: [String] = [], shrinks: [String] = [], tight: [String] = [], checked = 0
        for locale in manifest.args.keys.sorted() {
            let data = try TestRepo.data("docs/strings/\(locale).json")
            let catalogue = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: String])
            let keys = orderedKeys(data)
            let args = manifest.args[locale] ?? [:]
            for slot in manifest.slots {
                let slotKeys = Self.expand(slot.keys ?? [], exclude: slot.exclude ?? [], in: keys)
                var items: [(String, String)] = slot.literals.map { ($0[locale] ?? []).map { ("(value)", $0) } }
                    ?? slotKeys.map { ($0, fill(catalogue[$0] ?? "", args)) }
                if slot.join == true { items = [(slotKeys.joined(separator: " + "), items.map(\.1).joined(separator: " "))] }
                if slot.upper == true { items = items.map { ($0.0, $0.1.uppercased(with: Locale(identifier: locale))) } }
                var room = slot.width
                if let r = slot.reserve {
                    let texts = r.literals ?? Self.expand(r.keys ?? [], exclude: [], in: keys).map { fill(catalogue[$0] ?? "", args) }
                    room -= (texts.map { width($0, r.size, r.weight) }.max() ?? 0) + r.extra
                }
                for (key, text) in items {
                    checked += 1
                    let w = width(text, slot.size, slot.weight)
                    let line = "\(slot.id) \(locale) \(Int(w))/\(Int(room)) \(key) \"\(text)\""
                    // A `.singleLine()` text shrinks to `scale` before it would wrap or truncate.
                    if w > room / (slot.scale ?? 1) { over.append(line) }
                    else if w > room { shrinks.append(line) }
                    else if w > room * 0.93 { tight.append(line) }
                }
            }
        }
        let report = (["Checked \(checked) texts (SF Pro).", "OVER: \(over.count)"] + over + ["SHRINKS: \(shrinks.count)"] + shrinks
                      + ["TIGHT: \(tight.count)"] + tight)
            .joined(separator: "\n")
        print(report)
        add(XCTAttachment(string: report))
        XCTAssertGreaterThan(checked, 300)
        if ProcessInfo.processInfo.environment["SINGLE_LINE_STRICT"] == "1" {
            XCTAssertTrue(over.isEmpty, report)
        }
    }

    func testKeyPatternsMatchLikeTheWindowsTool() {
        let keys = ["wx.rain.light.day", "moment.storm.title", "moment.storm.body", "day.coming_up", "day.easter"]
        XCTAssertEqual(Self.expand(["moment.*.title"], exclude: [], in: keys), ["moment.storm.title"])
        XCTAssertEqual(Self.expand(["day.*"], exclude: ["day.coming_up"], in: keys), ["day.easter"])
    }
}
