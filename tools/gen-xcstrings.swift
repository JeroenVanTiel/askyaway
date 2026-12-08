// Generates ios/MeanwhileKit/Localizable.xcstrings from docs/strings/<locale>.json (NFR-007).
// The catalog is generated, never hand-edited. Placeholders such as {name} stay literal; the app
// fills them by name (L10n.swift), so locales may order them freely.
//
// Every <locale>.json in docs/strings is a locale (REQ-LOC-001): en is the source, and each other
// file must have exactly the same keys, non-empty values and the same {placeholders} per key.
// A locale is added by dropping its reviewed file next to en.json and regenerating.
//
//   swift tools/gen-xcstrings.swift           write the catalog
//   swift tools/gen-xcstrings.swift --check   exit 1 if the catalog is out of date (CI)
//   --root <dir>                              use <dir>/docs/strings and <dir>/ios/... (tests)
//
// Written in Swift (not TypeScript) so it runs on the macOS build host without Node.
import Foundation

let sourceLanguage = "en"

var root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
if let i = CommandLine.arguments.firstIndex(of: "--root"), i + 1 < CommandLine.arguments.count {
    root = URL(fileURLWithPath: CommandLine.arguments[i + 1])
}
let output = root.appendingPathComponent("ios/MeanwhileKit/Localizable.xcstrings")
let stringsDir = root.appendingPathComponent("docs/strings")

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("FAIL \(message)\n".utf8))
    exit(1)
}

let files = ((try? FileManager.default.contentsOfDirectory(atPath: stringsDir.path)) ?? [])
    .filter { $0.hasSuffix(".json") }
let found = files.map { String($0.dropLast(5)) }
guard found.contains(sourceLanguage) else { fail("\(sourceLanguage).json is missing in \(stringsDir.path)") }
let locales = [sourceLanguage] + found.filter { $0 != sourceLanguage }.sorted()

var catalogues: [String: [String: String]] = [:]
for locale in locales {
    let url = stringsDir.appendingPathComponent("\(locale).json")
    guard let data = try? Data(contentsOf: url),
          let object = try? JSONSerialization.jsonObject(with: data) as? [String: String] else {
        fail("cannot read \(url.path) as a flat string map")
    }
    catalogues[locale] = object
}

func placeholders(_ text: String) -> Set<String> {
    var out = Set<String>()
    var rest = Substring(text)
    while let open = rest.firstIndex(of: "{"), let close = rest[open...].firstIndex(of: "}") {
        out.insert(String(rest[rest.index(after: open)..<close]))
        rest = rest[rest.index(after: close)...]
    }
    return out
}

// Key completeness (REQ-LOC-001): same keys, no empty values, same placeholders as en.
let source = catalogues[sourceLanguage]!
var problems: [String] = []
for locale in locales {
    let cat = catalogues[locale]!
    for key in source.keys.sorted() where cat[key] == nil { problems.append("key \(key) missing in \(locale).json") }
    for key in cat.keys.sorted() where source[key] == nil { problems.append("key \(key) in \(locale).json is not in \(sourceLanguage).json") }
    for (key, value) in cat.sorted(by: { $0.key < $1.key }) {
        if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { problems.append("\(locale).json: \(key) is empty") }
        if let en = source[key], placeholders(en) != placeholders(value) {
            problems.append("\(locale).json: \(key) placeholders \(placeholders(value).sorted()) differ from \(placeholders(en).sorted())")
        }
    }
}
if !problems.isEmpty { fail(problems.joined(separator: "\nFAIL ")) }

var strings: [String: Any] = [:]
for key in source.keys {
    var localizations: [String: Any] = [:]
    for locale in locales {
        localizations[locale] = ["stringUnit": ["state": "translated", "value": catalogues[locale]![key]!]]
    }
    strings[key] = ["extractionState": "manual", "localizations": localizations]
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
