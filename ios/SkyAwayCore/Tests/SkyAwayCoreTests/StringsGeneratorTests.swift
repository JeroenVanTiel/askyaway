// T110 (REQ-LOC-001, NFR-007): tools/gen-xcstrings.swift takes every locale file in docs/strings, and
// its key-completeness check fails on a missing key, an extra key, an empty value or different
// placeholders. Runs the real script on a temporary tree (macOS build host only).
#if os(macOS)
import XCTest

final class StringsGeneratorTests: XCTestCase {
    private struct Run {
        var status: Int32
        var stderr: String
        var catalog: [String: Any]?
    }

    private func run(_ locales: [String: [String: String]], check: Bool = false) throws -> Run {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("gen-\(UUID().uuidString)")
        let strings = root.appendingPathComponent("docs/strings")
        try FileManager.default.createDirectory(at: strings, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("ios/SkyAwayKit"), withIntermediateDirectories: true)
        // The generator also writes ios/SkyAway/AppShortcuts.xcstrings.
        try FileManager.default.createDirectory(at: root.appendingPathComponent("ios/SkyAway"), withIntermediateDirectories: true)
        for (locale, map) in locales {
            try JSONSerialization.data(withJSONObject: map).write(to: strings.appendingPathComponent("\(locale).json"))
        }
        try Data("# not a locale\n".utf8).write(to: strings.appendingPathComponent("README.md"))
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["swift", TestSupport.url("tools/gen-xcstrings.swift").path, "--root", root.path] + (check ? ["--check"] : [])
        let err = Pipe()
        process.standardError = err
        process.standardOutput = Pipe()
        try process.run()
        process.waitUntilExit()
        let stderr = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let data = try? Data(contentsOf: root.appendingPathComponent("ios/SkyAwayKit/Localizable.xcstrings"))
        return Run(status: process.terminationStatus, stderr: stderr,
                   catalog: data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] })
    }

    func testEveryLocaleFileBecomesACatalogLocale() throws {
        let result = try run([
            "en": ["onb.cta": "Show their sky", "set.home": "Home {city}"],
            "nl": ["onb.cta": "Laat hun lucht zien", "set.home": "Thuis {city}"],
            "ar": ["onb.cta": "أرني سماءهم", "set.home": "{city} المنزل"],
        ])
        XCTAssertEqual(result.status, 0, result.stderr)
        let strings = try XCTUnwrap(result.catalog?["strings"] as? [String: [String: Any]])
        let locs = try XCTUnwrap(strings["set.home"]?["localizations"] as? [String: Any])
        XCTAssertEqual(Set(locs.keys), ["en", "nl", "ar"])
        XCTAssertEqual(result.catalog?["sourceLanguage"] as? String, "en")
    }

    func testMissingKeyFails() throws {
        let result = try run(["en": ["a.x": "x", "a.y": "y"], "ar": ["a.x": "س"]])
        XCTAssertNotEqual(result.status, 0)
        XCTAssertTrue(result.stderr.contains("a.y missing in ar.json"), result.stderr)
        XCTAssertNil(result.catalog, "nothing is written on failure")
    }

    func testExtraKeyEmptyValueAndPlaceholderMismatchFail() throws {
        let result = try run(["en": ["a.x": "Hi {name}", "a.y": "y"],
                              "de": ["a.x": "Hallo {nmae}", "a.y": " ", "a.z": "z"]])
        XCTAssertNotEqual(result.status, 0)
        XCTAssertTrue(result.stderr.contains("a.z in de.json is not in en.json"), result.stderr)
        XCTAssertTrue(result.stderr.contains("de.json: a.y is empty"), result.stderr)
        XCTAssertTrue(result.stderr.contains("de.json: a.x placeholders"), result.stderr)
    }

    func testRepositoryCatalogIsUpToDate() throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["swift", TestSupport.url("tools/gen-xcstrings.swift").path, "--check"]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0, "run: swift tools/gen-xcstrings.swift")
    }
}
#endif
