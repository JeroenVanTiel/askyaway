# String catalogues

All user-facing copy lives in `en.json` and `nl.json` (NFR-007). No hard-coded copy in clients.
`npm run check:strings` (CI) fails when the two files have different key sets or an empty value.

## Format

- Flat JSON object: `"dotted.key": "text"`. No nesting.
- Placeholders use single braces: `{name}`, `{city}`, `{holiday}`. Every locale keeps the same
  placeholders for a key.
- Keys are lowercase, `snake_case` within a segment, segments joined by dots.
- Keys are never reused for a different meaning. To change meaning, add a new key.

## Key prefixes

| Prefix | Use | Shape |
|--------|-----|-------|
| `wx.` | Status line from `place_file.now.summary_key` | `wx.<condition>.<intensity>.<day\|night>` |
| `moment.` | Moment notifications and cards (spec moment types) | `moment.<type>.title`, `moment.<type>.body` |
| `day.` | Holiday and important-day names (`days[].name_key`) | `day.<key>`; `day.coming_up` is the section title |
| `badge.` | Call badges (REQ-DAY-003) | `badge.good_time`, `badge.early`, `badge.late` |
| `onb.` | Onboarding (REQ-ONB-001, REQ-ONB-002) | `onb.<element>` |
| `set.` | Settings screen | `set.<element>` |
| `pay.` | Paywall | `pay.<element>` |
| `call.` | Call buttons on Their day (linked contact) | `call.<channel>` |
| `trial.` | Free-trial reminder notification | `trial.<element>` |
| `checkin.` | M3 test check-in on day 7 and day 30 (spec 11) | `checkin.<element>` |

## Weather summary keys

`wx.<condition>.<intensity>.<day|night>`, e.g. `wx.rain.light.night`.

- `condition`: `clear`, `partly_cloudy`, `overcast`, `fog`, `drizzle`, `rain`, `snow`, `thunderstorm`
- `intensity`: `light`, `moderate`, `heavy` for `drizzle`, `rain`, `snow`; `none` for every other
  condition
- `day|night`: from `now.is_day`

The pipeline picks the key; clients only look it up. A new condition needs a key for every
intensity and both day and night, in both locales.

## Moment types

`moment.<type>.*` exists for each type in the place-file schema: `first_snow`, `heat_wave`,
`cold_snap`, `storm`, `earthquake`, `hazard_alert`, `holiday_tomorrow`.

## Day keys

`day.<key>` matches `name_key` in place files and `key` in `important-days.v1` rules
(e.g. `mothers_day`). The place file also carries `name_local` and `name_en`; clients prefer the
catalogue entry and fall back to those when the key is unknown to an older app build.

## Adding a locale

Add `<locale>.json` with the same keys, and extend `LOCALES` in `tools/check-strings.ts`.
