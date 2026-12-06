# @meanwhile/important-days

Zero-dependency evaluator for the important-days rule table (`/data/important-days.v1.json`,
schema `/schemas/important-days.v1.schema.json`, spec section 7.3).

```ts
import { daysInRange } from "@meanwhile/important-days";
daysInRange(table, "NL", "2027-04-20", "2027-06-18");
// [{ date: "2027-05-09", kind: "important_day", name_key: "day.mothers_day" }]
```

`daysInRange(table, country, fromDate, toDate)` takes inclusive `YYYY-MM-DD` bounds and returns
place-file `days` items sorted by date. Names are looked up by `name_key` (`day.<key>`) in the
string catalogues.

## Rule kinds

- `{ fixed: "MM-DD" }`
- `{ month, weekday, nth }`: ISO weekday (1 = Monday ... 7 = Sunday), `nth` 1-5, or -1 for the
  last such weekday in the month. A nonexistent 5th weekday yields no date that year.
- `{ easter: "western" | "orthodox", offset_days }`: western uses the Anonymous Gregorian
  algorithm, orthodox the Julian computus converted to the Gregorian calendar.

## France exception (Mother's Day)

The schema has no field for exceptions, so it lives in the evaluator, keyed on
`key = mothers_day` and `country = FR`. The table entry is the plain last-Sunday-of-May rule
(`nth: -1`). When that Sunday is Pentecost (western Easter + 49 days), the date moves to the first
Sunday of June (2023 and 2034 are such years). The same rule for other countries (for example MA)
is not affected. See `evaluate.ts`, `isFrenchMothersDay`.

## Table coverage

20 countries, all with both Mother's Day and Father's Day: NL, BE, DE, GB, IE, FR, PL, US, CA, AU,
MX, PH, IN, TR, MA, SR, ID, BR, EG, JO. No country was omitted. LB (in the spec seed rule) is not
in the M0 country list.

All `source_url` values resolve (HTTP 200) and are Wikipedia articles, not primary sources.
For NL, FR, PL and ID the article text was checked to contain the date rule. Replacing these with
official sources is part of the manual check (T025).

## Needs verification

Rules the owner should check against a primary source before release:

- MA Mother's Day (last Sunday of May): only found as an entry in a Wikipedia country list.
- MA Father's Day (third Sunday of June): cited from a holiday-listing site only.
- EG, JO Father's Day (21 June): Wikipedia describes 21 June as observed "in several Arab
  countries"; no country-specific source found.
- SR (Suriname) Mother's Day (second Sunday of May) and Father's Day (third Sunday of June):
  list entries only.
- IN, TR Mother's Day (second Sunday of May): list entries only. IN and TR Father's Day are not
  public holidays.
- BE Father's Day: the source says "second Sunday of June or 14 June"; the table uses the
  second Sunday.
- ID Father's Day (12 November): unofficial, declared locally in 2006.
- DE Father's Day: Ascension Day (Easter + 39); regional names (Herrentag) do not change the date.
