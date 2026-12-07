import XCTest
import MeanwhileKit

/// NFR-007: the String Catalog is generated from docs/strings and never edited by hand.
final class StringCatalogTests: XCTestCase {
    private func json(_ path: String) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: TestRepo.data(path)) as? [String: Any])
    }

    func testCatalogMatchesDocsStringsExactly() throws {
        let catalog = try json("ios/MeanwhileKit/Localizable.xcstrings")
        XCTAssertEqual(catalog["sourceLanguage"] as? String, "en")
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        for locale in ["en", "nl"] {
            let source = try XCTUnwrap(json("docs/strings/\(locale).json") as? [String: String])
            XCTAssertEqual(Set(strings.keys), Set(source.keys), "keys differ for \(locale); run swift tools/gen-xcstrings.swift")
            for (key, value) in source {
                let locs = strings[key]?["localizations"] as? [String: [String: [String: String]]]
                XCTAssertEqual(locs?[locale]?["stringUnit"]?["value"], value, "\(locale) \(key) is stale")
            }
        }
    }

    func testLookupInEnglishAndDutch() {
        XCTAssertEqual(L10n.string("onb.cta", locale: "en"), "Show their sky")
        XCTAssertEqual(L10n.string("badge.late", locale: "en"), "Late there")
        XCTAssertNotEqual(L10n.string("onb.cta", locale: "nl"), "Show their sky")
        XCTAssertNotEqual(L10n.string("onb.cta", locale: "nl"), "onb.cta")
    }

    func testPlaceholdersAreFilledByName() {
        XCTAssertEqual(L10n.string("onb.preview_caption", ["city": "Cebu City"], locale: "en"),
                       "The sky over Cebu City right now")
        XCTAssertEqual(L10n.string("moment.first_snow.body", ["name": "Lena"], locale: "en"),
                       "It has started to snow where Lena is.")
    }

    func testUnknownKeyFallsBackToTheKey() {
        XCTAssertEqual(L10n.string("does.not.exist", locale: "en"), "does.not.exist")
        XCTAssertFalse(L10n.has("does.not.exist"))
        XCTAssertTrue(L10n.has("wx.rain.light.day"))
    }
}
