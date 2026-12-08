import Foundation
import MeanwhileKit

/// All copy goes through docs/strings (NFR-007). Keys the screens need but the locked catalogue
/// does not have yet are listed in `Copy.Pending`; they render nothing until the catalogue gains
/// them (recorded as an S09 blocker), then light up with no code change.
enum Copy {
    static func text(_ key: String, _ args: [String: String] = [:]) -> String {
        L10n.string(key, args)
    }

    /// The text for a key, or nil when the catalogue does not have it.
    static func optional(_ key: String, _ args: [String: String] = [:]) -> String? {
        L10n.has(key) ? L10n.string(key, args) : nil
    }

    /// Proposed keys, not in docs/strings yet (S09 blocker). Placeholders as documented.
    enum Pending {
        /// "Updated {hours} h ago" (REQ-SKY-004). Same key S10 proposed for the widget.
        static let staleLabel = "sky.updated_ago"
        /// "{time} where you are" (main screen header).
        static let whereYouAre = "main.where_you_are"
        /// "Add someone" (main screen button).
        static let addSomeone = "main.add_someone"
        /// "Their next 24 hours".
        static let next24Hours = "theirday.next_24_hours"
        /// "Their time. Sunrise {sunrise}, sunset {sunset}."
        static let theirTime = "theirday.their_time"
        /// "Your time. The bar shows when you are both awake."
        static let yourTime = "theirday.your_time"
        /// "Good time to call: {day} {range}"
        static let callWindow = "theirday.call_window"
        /// "No shared waking hours today"
        static let noOverlap = "theirday.no_overlap"
        /// "Next shared hours: {day} {range}"
        static let nextOverlap = "theirday.next_overlap"
        /// "Public holiday" / "Important day" (days[].kind).
        static let kindPublicHoliday = "theirday.kind.public_holiday"
        static let kindImportantDay = "theirday.kind.important_day"
        /// "Stays on this phone." (onboarding name hint).
        static let nameHint = "onb.name_hint"
        /// "No account and no location access. You choose a city, not a person."
        static let privacyNote = "onb.privacy_note"
        /// "{time} now" (city search result).
        static let resultNow = "onb.result_now"
        /// "Default waking hours" and per-place section footer.
        static let defaultWakingWindow = "set.default_waking_window"
        /// Per-type notification toggle labels: set.notify.<moment type>.
        static func notifyToggle(_ type: String) -> String { "set.notify.\(type)" }
        /// "Data and attribution" lines in About.
        static let aboutBody = "set.about_body"
    }
}
