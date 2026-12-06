# QA checklist

Manual sign-offs that automated checks cannot give. A line stays unchecked until the named person
ticks it and adds the date.

## Sky model (sprint S02)

- [x] Product owner has reviewed `docs/qa/sky-contact-sheet.png` (all 12 skies) and approves the
  colours, overlays and horizon. Signed off by: JJMvanTiel Date: 2026-12-06
  (sheet as of commit 1fcb102: decision 7, calm cumulus clouds, curved hill, sun and moon on the
  hill at sun_x and moon_x)

Regenerate the sheet with `npx tsx tools/render-contact-sheet.ts` after any change to the sky
model or the fixtures.

## Important-days rules (S04, T025)

Manual check: open each source, confirm the rule and that the 2027 date below is correct, then
tick the line and append the date verified and reviewer initials. One line per rule entry in
`data/important-days.v1.json`. Rules marked "needs verification" are listed in
`packages/important-days/README.md`.

- [ ] mothers_day NL, rule 2nd Sunday of May, 2027: 2027-05-09, source https://nl.wikipedia.org/wiki/Moederdag
- [ ] mothers_day US BE DE CA AU PH IN TR SR BR, rule 2nd Sunday of May, 2027: 2027-05-09, source https://en.wikipedia.org/wiki/Mother%27s_Day (needs verification: IN, TR, SR)
- [ ] mothers_day MX, rule fixed 10 May, 2027: 2027-05-10, source https://es.wikipedia.org/wiki/D%C3%ADa_de_la_Madre
- [ ] mothers_day PL, rule fixed 26 May, 2027: 2027-05-26, source https://pl.wikipedia.org/wiki/Dzie%C5%84_Matki
- [ ] mothers_day EG JO, rule fixed 21 March, 2027: 2027-03-21, source https://en.wikipedia.org/wiki/Mother%27s_Day
- [ ] mothers_day GB IE, rule Easter - 21 days (western), 2027: 2027-03-07, source https://en.wikipedia.org/wiki/Mothering_Sunday
- [ ] mothers_day FR, rule last Sunday of May, first Sunday of June if Pentecost, 2027: 2027-05-30, source https://fr.wikipedia.org/wiki/F%C3%AAte_des_m%C3%A8res
- [ ] mothers_day MA, rule last Sunday of May, 2027: 2027-05-30, source https://en.wikipedia.org/wiki/Mother%27s_Day (needs verification)
- [ ] mothers_day ID, rule fixed 22 December, 2027: 2027-12-22, source https://id.wikipedia.org/wiki/Hari_Ibu
- [ ] fathers_day NL, rule 3rd Sunday of June, 2027: 2027-06-20, source https://nl.wikipedia.org/wiki/Vaderdag
- [ ] fathers_day FR, rule 3rd Sunday of June, 2027: 2027-06-20, source https://fr.wikipedia.org/wiki/F%C3%AAte_des_p%C3%A8res
- [ ] fathers_day US CA GB IE MX PH IN TR MA SR, rule 3rd Sunday of June, 2027: 2027-06-20, source https://en.wikipedia.org/wiki/Father%27s_Day (needs verification: IN, TR, MA, SR)
- [ ] fathers_day BE, rule 2nd Sunday of June, 2027: 2027-06-13, source https://en.wikipedia.org/wiki/Father%27s_Day (needs verification)
- [ ] fathers_day DE, rule Easter + 39 days (Ascension Day, western), 2027: 2027-05-06, source https://en.wikipedia.org/wiki/Father%27s_Day
- [ ] fathers_day PL, rule fixed 23 June, 2027: 2027-06-23, source https://pl.wikipedia.org/wiki/Dzie%C5%84_Ojca
- [ ] fathers_day AU, rule 1st Sunday of September, 2027: 2027-09-05, source https://en.wikipedia.org/wiki/Father%27s_Day
- [ ] fathers_day BR, rule 2nd Sunday of August, 2027: 2027-08-08, source https://en.wikipedia.org/wiki/Father%27s_Day
- [ ] fathers_day EG JO, rule fixed 21 June, 2027: 2027-06-21, source https://en.wikipedia.org/wiki/Father%27s_Day (needs verification)
- [ ] fathers_day ID, rule fixed 12 November, 2027: 2027-11-12, source https://id.wikipedia.org/wiki/Hari_Ayah (needs verification)
