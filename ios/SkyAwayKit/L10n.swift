import Foundation

/// Looks up copy from the generated String Catalog (docs/strings, NFR-007). Placeholders use the
/// docs/strings form `{name}` and are filled by name, so every locale may order them freely.
public enum L10n {
    /// - Parameters:
    ///   - key: a docs/strings key, e.g. `wx.rain.light.night`.
    ///   - args: placeholder values by name, e.g. `["city": "Cebu City"]`.
    ///   - locale: force a catalogue locale ("en", "nl"); nil follows the device language.
    /// - Returns: the localised text, or the key itself when it is unknown.
    public static func string(_ key: String, _ args: [String: String] = [:], locale: String? = nil) -> String {
        let locale = locale ?? forcedLocale
        var text = bundle(for: locale).localizedString(forKey: key, value: missing, table: "Localizable")
        if text == missing { text = key } else if let pseudo { text = pseudo(text) }
        for (name, value) in args {
            text = text.replacingOccurrences(of: "{\(name)}", with: value)
        }
        // `{app}` is the brand placeholder (the name is not final); it comes from `web.brand`.
        if args["app"] == nil, key != brandKey, text.contains("{app}") {
            text = text.replacingOccurrences(of: "{app}", with: string(brandKey, locale: locale))
        }
        return text
    }

    /// True when the catalog has the key (e.g. a `days[].name_key` an older build does not know).
    public static func has(_ key: String) -> Bool {
        bundle(for: "en").localizedString(forKey: key, value: missing, table: "Localizable") != missing
    }

    /// Pseudo-localisation for layout tests (T110, REQ-LOC-001): applied to every catalogue string
    /// before its placeholders are filled. Tests only; nil in the app.
    nonisolated(unsafe) public static var pseudo: ((String) -> String)?

    /// A catalogue locale ("nl") for every lookup without one, for snapshots in another language.
    /// Tests only; nil in the app, which follows the device language.
    nonisolated(unsafe) public static var forcedLocale: String?

    private static let missing = "\u{1}missing\u{1}"
    private static let brandKey = "web.brand"

    private static func bundle(for locale: String?) -> Bundle {
        guard let locale,
              let path = SkyAwayKit.bundle.path(forResource: locale, ofType: "lproj"),
              let bundle = Bundle(path: path) else { return SkyAwayKit.bundle }
        return bundle
    }
}
