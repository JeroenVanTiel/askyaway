# Single-line text check (iOS, en + nl), 2026-12-12

Estimate on Windows with Inter (a little wider than SF Pro) at the default text size on a 375 pt iPhone SE.
Regenerate: `npx tsx tools/check-single-line.ts`. Exact check on the Mac: `SingleLineTextTests` (SF Pro).
Slots, fonts and widths: `docs/qa/single-line.v1.json`.

How the app keeps text on one line (2026-12-12, was 57 over):

- `.singleLine()` (Theme.swift): one line, shrinking to at most 80 % before it would wrap; at
  accessibility sizes text wraps again.
- Fonts one step smaller where text overflowed: panel status line and badge, their day captions,
  call line, quiet moments, coming up rows, preview caption, paywall title, waking hours row.
- More width: their day card and coming up rows have 16 pt side padding (was 20), the date column
  is 92 pt minimum instead of a fixed 96, and the preview caption has 20 pt padding (was 24).
- Sky panel: the call badge stays beside the text when everything fits there; otherwise (mainly
  the Dutch "Goed moment om te bellen") it goes under the text, so the text keeps the full width.
- "No shared hours today" and "Next shared hours…" are two lines instead of one long sentence.
- Left to wrap on purpose: the two longest holiday names and the widget tip title (a 34 pt title).

```
Checked 368 texts in 39 slots (en, nl), Inter estimate.

OVER (wraps or truncates, even shrunk): 4
  theirday.day_names           en   262 / 195  74%  day.immaculate_conception      "Feast of the Immaculate Conception"
  theirday.day_names           nl   275 / 195  71%  day.immaculate_conception      "Feest van de Onbevlekte Ontvangenis"
  onb.widget_title             en   588 / 335  57%  onb.widget_title               "Keep their sky on your home screen"
  onb.widget_title             nl   562 / 335  60%  onb.widget_title               "Houd hun lucht op je beginscherm"

SHRINKS (fits on one line, shrunk to the % shown): 14
  theirday.captions            en   321 / 303  94%  theirday.your_time             "Your time. The bar shows when you are both awake."
  theirday.captions            nl   317 / 303  96%  theirday.their_time            "Hun tijd. Zonsopkomst 06:12, zonsondergang 18:47."
  theirday.captions            nl   371 / 303  82%  theirday.your_time             "Jouw tijd. De balk laat zien wanneer jullie allebei wakker zijn."
  theirday.call_line           en   306 / 303  99%  theirday.next_overlap          "Next shared hours: tomorrow 07:00–16:00"
  theirday.call_line           nl   353 / 303  86%  theirday.call_window           "Goed moment om te bellen: morgen 07:00–16:00"
  theirday.call_line           nl   335 / 303  90%  theirday.next_overlap          "Volgende gedeelde uren: morgen 07:00–16:00"
  theirday.quiet_row           nl   264 / 233  88%  moment.hazard_alert.title      "Weerswaarschuwing voor Cebu City"
  onb.preview_caption          en   241 / 237  98%  onb.preview_caption            "The sky over Cebu City right now"
  onb.preview_caption          nl   292 / 237  81%  onb.preview_caption            "De lucht boven Cebu City op dit moment"
  set.toggles                  en   273 / 252  92%  set.awake_reminder             "Remind me when Mama wakes up"
  set.toggles                  nl   291 / 252  87%  set.notify.important_day       "Herinneringen aan bijzondere dagen"
  set.toggles                  nl   293 / 252  86%  set.awake_reminder             "Herinner me als Mama wakker wordt"
  set.waking_row               en   150 / 139  93%  set.default_waking_window      "Default waking hours"
  set.waking_row               nl   173 / 139  81%  set.default_waking_window      "Standaard wakkere uren"

TIGHT (93-100% of the room, check on device): 10
  theirday.call_line           en   295 / 303       theirday.call_window           "Good time to call: tomorrow 07:00–16:00"
  theirday.day_names           en   183 / 195       day.second_christmas_day       "Second Day of Christmas"
  theirday.day_label           en    91 / 92        (value)                        "Wed 24 Sept"
  theirday.quiet_row           en   224 / 233       moment.hazard_alert.title      "Weather warning for Cebu City"
  widget.lock_summary          en   139 / 140       wx.rain.heavy.night            "Pouring with rain tonight"
  widget.lock_summary          nl   137 / 140       wx.drizzle.moderate.day        "Aanhoudende motregen"
  widget.lock_summary          nl   137 / 140       wx.drizzle.moderate.night      "Aanhoudende motregen"
  pay.trial                    nl   322 / 335       pay.trial                      "7 dagen gratis, daarna € 24,99 per jaar."
  set.nav_titles               nl   258 / 263       set.about                      "Over de app en bronvermelding"
  set.rows                     nl   301 / 311       set.notifications_off          "Meldingen staan uit voor A Sky Away."
```
