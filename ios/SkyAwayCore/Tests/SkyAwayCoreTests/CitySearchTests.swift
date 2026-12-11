import Foundation
import XCTest
@testable import SkyAwayCore

/// Golden tests for the Swift city search against /fixtures/city-search.json and the city index.
/// Foundation on Windows has no gzip, so the tests read the decompressed index produced by
/// `npm run city-index:raw`. No URLSession is used anywhere in this file.
final class CitySearchTests: XCTestCase {
    struct Golden: Decodable {
        let query: String
        let expectedTopIds: [Int]
        let note: String
        enum CodingKeys: String, CodingKey { case query, expectedTopIds = "expected_top_ids", note }
    }

    /// Loaded once: decoding 170k rows is the slow part and is not what the tests measure.
    static var cached: CitySearch?

    static func loadSearch() throws -> CitySearch {
        if let cached = cached { return cached }
        let url = TestSupport.url("data/city-index.v1.json")
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw IndexMissing.missingIndex(url.path)
        }
        let search = try CitySearch(indexData: Data(contentsOf: url))
        cached = search
        return search
    }

    enum IndexMissing: Error, CustomStringConvertible {
        case missingIndex(String)
        var description: String {
            switch self {
            case .missingIndex(let p):
                return "Missing \(p). Run `npm ci && npm run city-index:raw` at the repo root first (Foundation has no gzip)."
            }
        }
    }

    func testGoldenFixtureCases() throws {
        let search = try Self.loadSearch()
        let golden = try JSONDecoder().decode([Golden].self, from: TestSupport.data("fixtures/city-search.json"))
        XCTAssertGreaterThanOrEqual(golden.count, 15)
        XCTAssertTrue(golden.contains { $0.expectedTopIds.isEmpty })
        for c in golden {
            let ids = search.search(c.query).map(\.id)
            if c.expectedTopIds.isEmpty {
                XCTAssertEqual(ids, [], "\(c.query.debugDescription): \(c.note)")
            } else {
                XCTAssertEqual(Array(ids.prefix(c.expectedTopIds.count)), c.expectedTopIds, "\(c.query.debugDescription): \(c.note)")
            }
        }
    }

    func testResultShape() throws {
        let first = try XCTUnwrap(try Self.loadSearch().search("Vanc").first)
        XCTAssertEqual(first.id, 6173331)
        XCTAssertEqual(first.name, "Vancouver")
        XCTAssertEqual(first.country, "CA")
        XCTAssertEqual(first.admin1, "British Columbia")
        XCTAssertEqual(first.tz, "America/Vancouver")
        XCTAssertEqual(first.lat, 49.2497, accuracy: 0.01)
        XCTAssertEqual(first.lon, -123.1193, accuracy: 0.01)
        XCTAssertGreaterThan(first.population, 500_000)
    }

    func testQueryContainingPipeReturnsNothing() throws {
        XCTAssertEqual(try Self.loadSearch().search("vanc|keulen"), [])
        XCTAssertEqual(try Self.loadSearch().search("|"), [])
    }

    func testWhitespaceOnlyQueryReturnsNothing() throws {
        XCTAssertEqual(try Self.loadSearch().search(" \t\n "), [])
    }

    func testLimitIsRespected() throws {
        let search = try Self.loadSearch()
        XCTAssertEqual(search.search("a", limit: 3).count, 3)
        XCTAssertEqual(search.search("a", limit: 0), [])
        XCTAssertLessThanOrEqual(search.search("a").count, 10)
    }

    func testDecomposedAndComposedQueriesAgree() throws {
        let search = try Self.loadSearch()
        let composed = search.search("Krak\u{00F3}w").map(\.id)
        let decomposed = search.search("Krako\u{0301}w").map(\.id)
        XCTAssertFalse(composed.isEmpty)
        XCTAssertEqual(composed, decomposed)
    }

    func testRejectsGzippedInputWithAClearError() {
        XCTAssertThrowsError(try CitySearch(indexData: Data([0x1f, 0x8b, 0x08, 0x00]))) { error in
            XCTAssertEqual(error as? CitySearchError, .gzippedInput)
        }
    }

    func testLandCodeMapsToALandscapeMissingOrUnknownIsHills() throws {
        let json = #"{"v":1,"generated_at":"x","attribution":"x","tz":["UTC"],"admin1":[],"cities":["#
            + #"[1,"Alpa","alpa","AA",null,0,0,0,30,1],[2,"Alpb","alpb","AA",null,0,0,0,20,4],"#
            + #"[3,"Alpc","alpc","AA",null,0,0,0,10],[4,"Alpd","alpd","AA",null,0,0,0,5,9]]}"#
        let search = try CitySearch(indexData: Data(json.utf8))
        XCTAssertEqual(search.search("alp").map(\.land), [.mountains, .city, .hills, .hills])
    }

    func testRejectsUnsupportedVersion() {
        let json = #"{"v":2,"generated_at":"x","attribution":"x","tz":[],"admin1":[],"cities":[]}"#
        XCTAssertThrowsError(try CitySearch(indexData: Data(json.utf8)))
    }

    func testFoldMatchesReference() {
        XCTAssertEqual(foldSearchText("Tromsø"), "tromso")
        XCTAssertEqual(foldSearchText("Kraków"), "krakow")
        XCTAssertEqual(foldSearchText("Straße"), "strasse")
        XCTAssertEqual(foldSearchText("Łódź"), "lodz")
        XCTAssertEqual(foldSearchText("Þórshöfn"), "thorshofn")
        XCTAssertEqual(foldSearchText("Ærø"), "aero")
        XCTAssertEqual(foldSearchText("Đà Nẵng"), "da nang")
        XCTAssertEqual(foldSearchText("  keep spaces "), "  keep spaces ")
    }

    /// Records the 4-character query time on this machine (device measurement is S15).
    func testFourCharacterQueryTime() throws {
        let search = try Self.loadSearch()
        func time(_ q: String, runs: Int) -> Double {
            _ = search.search(q) // warm-up
            let start = Date()
            for _ in 0..<runs { _ = search.search(q) }
            return Date().timeIntervalSince(start) / Double(runs) * 1000
        }
        let typical = time("vanc", runs: 20)
        let worstCase = time("zzzq", runs: 5) // no match: scans the whole index
        print("CITY SEARCH 4-char query: typical(\"vanc\")=\(typical) ms, full-scan(\"zzzq\")=\(worstCase) ms, rows=\(search.cityCount)")
        XCTAssertLessThan(worstCase, 500, "a full scan should stay well under half a second even in a debug build")
    }
}
