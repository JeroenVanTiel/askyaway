import Foundation
import SkyAwayKit

/// All copy goes through docs/strings (NFR-007). `Copy.optional` renders nothing for a key an older
/// catalogue lacks, so a screen never shows a raw key.
enum Copy {
    static func text(_ key: String, _ args: [String: String] = [:]) -> String {
        L10n.string(key, args)
    }

    /// The text for a key, or nil when the catalogue does not have it.
    static func optional(_ key: String, _ args: [String: String] = [:]) -> String? {
        L10n.has(key) ? L10n.string(key, args) : nil
    }

    /// Keys used by the S09 screens (added to docs/strings 2026-12-07). Placeholders as documented.
    enum Keys {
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
        static let warningsNote = "set.warnings_note"

        // Proposed in S11, not yet in docs/strings (owner approval pending). Rendered with
        // `Copy.optional`, so they show nothing until added.
        /// "In 3 days it is {day} where {name} is."
        static let reminderSoon = "remind.in_3_days"
        /// "Today it is {day} where {name} is."
        static let reminderToday = "remind.today"
        /// Sky card (REQ-MOM-005, UI example 4): "A moment", "Not now", "Your line",
        /// "Send with your messenger", the note under it, "A sky from A Sky Away", the default line
        /// "Thinking of you." and the big card title per type ("First snow").
        static let cardEyebrow = "card.eyebrow"
        static let cardNotNow = "card.not_now"
        static let cardLineLabel = "card.line_label"
        static let cardSend = "card.send"
        static let cardSendNote = "card.send_note"
        static let cardSignature = "card.signature"
        static let cardDefaultLine = "card.default_line"
        static func cardTitle(_ type: String) -> String { "card.title.\(type)" }
        /// "The sky where {name} is now" (Send this sky, REQ-DAY-008; on screen only).
        static let cardHeadlineNow = "card.headline.now"
        /// "Send this sky" (Their day button, REQ-DAY-008).
        static let sendSky = "theirday.send_sky"
        /// "Quiet moments" (Their day: moments shown without a notification).
        static let quietMoments = "theirday.quiet_moments"
        /// Paywall price lines: "{price} per year", "{price} per month", "{price} once".
        static let payPerYear = "pay.per_year"
        static let payPerMonth = "pay.per_month"
        static let payOnce = "pay.once"
        /// Renewal terms under the options (REQ-PAY-001).
        static let payTerms = "pay.terms"
        /// "Unlock with Premium" on a locked place after a downgrade (REQ-PLC-003).
        static let placeLocked = "main.locked"

        // Proposed in S16, not yet in docs/strings (owner approval pending). Rendered with
        // `Copy.optional`; each use has a fallback from approved copy or neutral symbols.
        /// "{name} is awake now. Good time to call." (REQ-DAY-006).
        static let awakeBody = "awake.body"
        /// Per-place toggle in Settings: "Remind me when {name} wakes up".
        static let awakeToggle = "set.awake_reminder"
        /// "From {day}, {name} is {new} instead of {old}." (REQ-DAY-007).
        static let offsetLine = "offset.change"
        /// "{hours} h ahead", "{hours} h behind", "the same time".
        static let offsetAhead = "offset.ahead"
        static let offsetBehind = "offset.behind"
        static let offsetSame = "offset.same"
        /// Notification title: "Time difference changes".
        static let offsetTitle = "offset.notice_title"

        // Free trial (spec §6.5 trial_terms, owner-approved 2026-12-11).
        /// "Free for {days} days, then {price} a year." and the note under it (paywall, yearly selected).
        static let payTrial = "pay.trial"
        static let payTrialNote = "pay.trial_note"
        /// Reminder 2 days before the trial ends: "Your free trial ends in 2 days. After that it's {price} a year. …"
        static let trialEndsSoon = "trial.ends_soon"
    }
}
