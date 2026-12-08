import Foundation
import MeanwhileKit

/// Locale-aware formatting for the screens. Clock times are always 24-hour HH:mm with tabular
/// digits (REQ-SKY-001); words (weekday, month, "tomorrow", degrees) come from the system locale,
/// not from hard-coded copy.
enum Formatting {
    /// "23:40" in the given zone.
    static func clock(_ date: Date, _ tz: TimeZone) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let c = cal.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    /// "07:00–16:00" (en dash).
    static func range(_ interval: DateInterval, _ tz: TimeZone) -> String {
        "\(clock(interval.start, tz))\u{2013}\(clock(interval.end, tz))"
    }

    /// "27 degrees Celsius" for VoiceOver, in the user's unit and language.
    static func spokenTemperature(celsius: Double, unit: TemperatureUnit, locale: Locale = .current) -> String {
        let formatter = MeasurementFormatter()
        formatter.locale = locale
        formatter.unitStyle = .long
        formatter.unitOptions = .providedUnit
        formatter.numberFormatter.maximumFractionDigits = 0
        let degrees = Double(TemperatureFormat.degrees(celsius: celsius, unit: unit))
        let measurement = Measurement(value: degrees, unit: unit == .celsius ? UnitTemperature.celsius : .fahrenheit)
        return formatter.string(from: measurement)
    }

    /// Weekday name in the place's zone, capitalised ("Sunday").
    static func weekday(_ date: Date, _ tz: TimeZone, locale: Locale = .current) -> String {
        var style = Date.FormatStyle(timeZone: tz).weekday(.wide)
        style.locale = locale
        return date.formatted(style).capitalized(with: locale)
    }

    /// "Sunday 29 November" for the main screen header, in home time.
    static func longDate(_ date: Date, _ tz: TimeZone, locale: Locale = .current) -> String {
        var style = Date.FormatStyle(timeZone: tz).weekday(.wide).day().month(.wide)
        style.locale = locale
        return date.formatted(style)
    }

    /// "Mon 30 Nov" for a yyyy-MM-dd local date.
    static func shortDay(_ localDate: String, locale: Locale = .current) -> String {
        guard let date = civilDate(localDate) else { return localDate }
        var style = Date.FormatStyle(timeZone: .gmt).weekday(.abbreviated).day().month(.abbreviated)
        style.locale = locale
        return date.formatted(style)
    }

    /// "Today", "Tomorrow" or a medium date, relative to `now` in the given zone.
    static func relativeDay(_ date: Date, now: Date, _ tz: TimeZone, locale: Locale = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = tz
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        formatter.doesRelativeDateFormatting = true
        // Used inside sentences ("Good time to call: tomorrow 07:00–16:00"), so no capital.
        formatter.formattingContext = .middleOfSentence
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        // DateFormatter compares with the real clock; shift the date by the injected clock's offset.
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: date)).day ?? 0
        let shown = cal.date(byAdding: .day, value: days, to: Date()) ?? date
        return abs(days) <= 1 ? formatter.string(from: shown) : formatter.string(from: date)
    }

    /// "Cebu City, Philippines": city plus the localised country name.
    static func cityAndCountry(_ city: PlaceCity, locale: Locale = .current) -> String {
        [city.name, countryName(city.country, locale: locale)].joined(separator: ", ")
    }

    /// "Washington, United States" or "Canada": admin region (when known) and country.
    static func regionAndCountry(admin1: String?, country: String, locale: Locale = .current) -> String {
        [admin1, countryName(country, locale: locale)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    static func countryName(_ code: String, locale: Locale = .current) -> String {
        locale.localizedString(forRegionCode: code) ?? code
    }

    static func civilDate(_ s: String) -> Date? {
        parseISO8601Millis("\(s)T00:00:00Z").map { Date(timeIntervalSince1970: $0 / 1000) }
    }
}
