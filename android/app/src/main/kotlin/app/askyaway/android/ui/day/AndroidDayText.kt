package app.askyaway.android.ui.day

import android.content.Context
import android.icu.text.DisplayContext
import android.icu.text.RelativeDateTimeFormatter
import app.askyaway.android.catalogueOrNull
import app.askyaway.android.ui.main.spokenTemperature
import app.askyaway.core.day.DayText
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

/** [DayText] backed by the generated string resources and ICU for "today" and "tomorrow". */
fun androidDayText(context: Context, locale: Locale = Locale.getDefault()): DayText {
    val relative = RelativeDateTimeFormatter.getInstance(
        android.icu.util.ULocale.forLocale(locale), null, RelativeDateTimeFormatter.Style.LONG,
        DisplayContext.CAPITALIZATION_FOR_MIDDLE_OF_SENTENCE,
    )
    return DayText(
        locale = locale,
        lookup = { key, args -> context.catalogueOrNull(key, args) },
        spokenTemperature = { d, unit -> spokenTemperature(d, unit, locale) },
        relativeDay = { at, now, zone ->
            val day = at.atZone(zone).toLocalDate()
            when (day.toEpochDay() - now.atZone(zone).toLocalDate().toEpochDay()) {
                0L -> relative.format(RelativeDateTimeFormatter.Direction.THIS, RelativeDateTimeFormatter.AbsoluteUnit.DAY)
                1L -> relative.format(RelativeDateTimeFormatter.Direction.NEXT, RelativeDateTimeFormatter.AbsoluteUnit.DAY)
                -1L -> relative.format(RelativeDateTimeFormatter.Direction.LAST, RelativeDateTimeFormatter.AbsoluteUnit.DAY)
                else -> DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(locale).format(day)
            }
        },
    )
}
