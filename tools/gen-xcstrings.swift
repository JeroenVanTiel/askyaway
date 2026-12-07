// Generates ios/MeanwhileKit/Localizable.xcstrings from docs/strings/<locale>.json (NFR-007).
// The catalog is generated, never hand-edited. Placeholders such as {name} stay literal; the app
// fills them by name (L10n.swift), so locales may order them freely.
//
//   swift tools/gen-xcstrings.swift           write the catalog
//   swift tools/gen-xcstrings.swift --check   exit 1 if the catalog is out of date (CI)
//
// Written in Swift (not TypeScript) so it runs on the macOS build host without Node.
import Foundation

let locales = ["en", "nl"]
let sourceLanguage = "en"

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let output = root.appendingPathComponent("ios/MeanwhileKit/Localizable.xcstrings")

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("FAIL \(message)\n".utf8))
    exit(1)
}

var catalogues: [String: [String: String]] = [:]
for locale in locales {
    let url = root.appendingPathComponent("docs/strings/\(locale).json")
    guard let data = try? Data(contentsOf: url),
          let object = try? JSONSerialization.jsonObject(with: data) as? [String: String] else {
        fail("cannot read \(url.path) as a flat string map")
    }
    catalogues[locale] = object
}

var strings: [String: Any] = [:]
for key in catalogues[sourceLanguage]!.keys {
    var localizations: [String: Any] = [:]
    for locale in locales {
        guard let value = catalogues[locale]?[key] else { fail("key \(key) missing in \(locale).json") }
        localizations[locale] = ["stringUnit": ["state": "translated", "value": value]]
    }
    strings[key] = ["extractionState": "manual", "localizations": localizations]
}
for locale in locales where Set(catalogues[locale]!.keys) != Set(catalogues[sourceLanguage]!.keys) {
    fail("\(locale).json and \(sourceLanguage).json have different keys")
}

let catalog: [String: Any] = ["sourceLanguage": sourceLanguage, "strings": strings, "version": "1.0"]
var generated = try JSONSerialization.data(withJSONObject: catalog,
                                           options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
generated.append(0x0A)

if CommandLine.arguments.contains("--check") {
    let current = try? Data(contentsOf: output)
    if current != generated {
        fail("\(output.path) is out of date; run: swift tools/gen-xcstrings.swift")
    }
    print("OK: Localizable.xcstrings matches docs/strings")
} else {
    try generated.write(to: output, options: .atomic)
    print("wrote \(output.path) (\(strings.count) keys, \(locales.joined(separator: ", ")))")
}
