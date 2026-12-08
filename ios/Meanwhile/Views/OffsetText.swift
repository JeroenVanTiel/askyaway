import Foundation
import MeanwhileKit

/// Copy for a time-difference change (REQ-DAY-007): "From Sunday, Lena is 1 h ahead instead of 2 h ahead."
/// Until the S16 keys are approved it falls back to a neutral "Lena: +2 h → +1 h".
enum OffsetText {
    static let lineKey = Copy.Keys.offsetLine
    /// Notification toggle type (NotificationPreferences), on by default.
    static let preferenceType = "offset_change"

    static func line(_ change: OffsetChange, name: String, homeTimeZone: TimeZone, locale: Locale = .current) -> String {
        if L10n.has(lineKey), let new = phrase(change.newOffset, locale: locale), let old = phrase(change.oldOffset, locale: locale) {
            var style = Date.FormatStyle(timeZone: homeTimeZone).weekday(.wide)
            style.locale = locale
            return Copy.text(lineKey, ["day": change.at.formatted(style), "name": name, "new": new, "old": old])
        }
        return "\(name): \(signed(change.oldOffset, locale: locale)) \u{2192} \(signed(change.newOffset, locale: locale))"
    }

    /// "6 h ahead", "6 h behind", "the same time".
    static func phrase(_ offset: Int, locale: Locale) -> String? {
        if offset == 0 { return Copy.optional(Copy.Keys.offsetSame) }
        return Copy.optional(offset > 0 ? Copy.Keys.offsetAhead : Copy.Keys.offsetBehind, ["hours": hours(offset, locale: locale)])
    }

    /// Absolute hours: "6", "5.5", "5,75".
    static func hours(_ offset: Int, locale: Locale) -> String {
        (Double(abs(offset)) / 3600).formatted(.number.precision(.fractionLength(0...2)).locale(locale))
    }

    static func signed(_ offset: Int, locale: Locale) -> String {
        (offset < 0 ? "\u{2212}" : "+") + hours(offset, locale: locale) + " h"
    }
}
