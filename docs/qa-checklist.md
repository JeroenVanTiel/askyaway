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

- [x] mothers_day NL, rule 2nd Sunday of May, 2027: 2027-05-09, source https://nl.wikipedia.org/wiki/Moederdag Verified 2026-12-13, Claude (rule matches the Wikipedia country table; 2027 date recomputed).
- [x] mothers_day US BE DE CA AU PH IN TR SR BR, rule 2nd Sunday of May, 2027: 2027-05-09, source https://en.wikipedia.org/wiki/Mother%27s_Day (needs verification: IN, TR, SR) Verified 2026-12-13, Claude (rule matches the Wikipedia country table; 2027 date recomputed).
- [x] mothers_day MX, rule fixed 10 May, 2027: 2027-05-10, source https://es.wikipedia.org/wiki/D%C3%ADa_de_la_Madre Verified 2026-12-13, Claude (rule matches the Wikipedia country table; 2027 date recomputed).
- [x] mothers_day PL, rule fixed 26 May, 2027: 2027-05-26, source https://pl.wikipedia.org/wiki/Dzie%C5%84_Matki Verified 2026-12-13, Claude (rule matches the Wikipedia country table; 2027 date recomputed).
- [x] mothers_day EG JO, rule fixed 21 March, 2027: 2027-03-21, source https://en.wikipedia.org/wiki/Mother%27s_Day Verified 2026-12-13, Claude (rule matches the Wikipedia country table; 2027 date recomputed).
- [x] mothers_day GB IE, rule Easter - 21 days (western), 2027: 2027-03-07, source https://en.wikipedia.org/wiki/Mothering_Sunday Verified 2026-12-13, Claude (rule matches the Wikipedia country table; 2027 date recomputed).
- [x] mothers_day FR, rule last Sunday of May, first Sunday of June if Pentecost, 2027: 2027-05-30, source https://fr.wikipedia.org/wiki/F%C3%AAte_des_m%C3%A8res Verified 2026-12-13, Claude (rule matches the Wikipedia country table; 2027 date recomputed).
- [x] mothers_day MA, rule last Sunday of May, 2027: 2027-05-30, source https://en.wikipedia.org/wiki/Mother%27s_Day (needs verification) Verified 2026-12-13, Claude (rule matches the Wikipedia country table; 2027 date recomputed).
- [x] mothers_day ID, rule fixed 22 December, 2027: 2027-12-22, source https://id.wikipedia.org/wiki/Hari_Ibu Verified 2026-12-13, Claude (rule matches the Wikipedia country table; 2027 date recomputed).
- [x] fathers_day NL, rule 3rd Sunday of June, 2027: 2027-06-20, source https://nl.wikipedia.org/wiki/Vaderdag Verified 2026-12-13, Claude (rule matches the Wikipedia country table; 2027 date recomputed).
- [x] fathers_day FR, rule 3rd Sunday of June, 2027: 2027-06-20, source https://fr.wikipedia.org/wiki/F%C3%AAte_des_p%C3%A8res Verified 2026-12-13, Claude (rule matches the Wikipedia country table; 2027 date recomputed).
- [x] fathers_day US CA GB IE MX PH IN TR MA SR, rule 3rd Sunday of June, 2027: 2027-06-20, source https://en.wikipedia.org/wiki/Father%27s_Day (needs verification: IN, TR, MA, SR) Verified 2026-12-13, Claude (rule matches the Wikipedia country table; 2027 date recomputed).
- [x] fathers_day BE, rule 2nd Sunday of June, 2027: 2027-06-13, source https://en.wikipedia.org/wiki/Father%27s_Day (needs verification) Verified 2026-12-13, Claude (rule matches the Wikipedia country table; 2027 date recomputed).
- [x] fathers_day DE, rule Easter + 39 days (Ascension Day, western), 2027: 2027-05-06, source https://en.wikipedia.org/wiki/Father%27s_Day Verified 2026-12-13, Claude (rule matches the Wikipedia country table; 2027 date recomputed).
- [x] fathers_day PL, rule fixed 23 June, 2027: 2027-06-23, source https://pl.wikipedia.org/wiki/Dzie%C5%84_Ojca Verified 2026-12-13, Claude (rule matches the Wikipedia country table; 2027 date recomputed).
- [x] fathers_day AU, rule 1st Sunday of September, 2027: 2027-09-05, source https://en.wikipedia.org/wiki/Father%27s_Day Verified 2026-12-13, Claude (rule matches the Wikipedia country table; 2027 date recomputed).
- [x] fathers_day BR, rule 2nd Sunday of August, 2027: 2027-08-08, source https://en.wikipedia.org/wiki/Father%27s_Day Verified 2026-12-13, Claude (rule matches the Wikipedia country table; 2027 date recomputed).
- [x] fathers_day EG JO, rule fixed 21 June, 2027: 2027-06-21, source https://en.wikipedia.org/wiki/Father%27s_Day (needs verification) Verified 2026-12-13, Claude (rule matches the Wikipedia country table; 2027 date recomputed).
- [x] fathers_day ID, rule fixed 12 November, 2027: 2027-11-12, source https://id.wikipedia.org/wiki/Hari_Ayah (needs verification) Verified 2026-12-13, Claude (rule matches the Wikipedia country table; 2027 date recomputed).

## Reach and reminders (S16)

Manual checks on a physical iPhone; not possible on the simulator build host.
The owner has no iPhone (2026-12-13): TestFlight testers do these with
`docs/qa/testflight-phone-checklist.md`; tick a line when a tester reports a pass.

- [ ] StandBy (REQ-SKY-005, T105): small and medium widgets on an iPhone on its side while charging
  show the sky full-bleed with readable text; in StandBy night mode (dark room) the sky is dim and
  the text is clearly readable in red. Snapshot references: `ios/SkyAwayWidgetTests/__Snapshots__/widget-standby-*.png`.
- [ ] Siri in English and Dutch (REQ-SYS-001, T107): "What time is it at Mama in {app}", "Is it a good
  time to call Mama in {app}", "Show Mama's sky in {app}"; answers offline (airplane mode).
- [ ] Control (REQ-SYS-002, T108): on iOS 18, add the control in Control Center and on the Lock Screen,
  choose a place, tap it: Their day for that place opens; delete that place: the control opens the
  first place. On an iOS 17 device the app installs and runs (no control offered).
- [ ] Awake reminder and offset notice (REQ-DAY-006, REQ-DAY-007, T104): turn on the awake reminder for
  a place, receive one notification when the call window opens; a notice arrives 2 days before a
  daylight-saving change at 09:00.
- [ ] Locales (REQ-LOC-001, T110): native-speaker sign-off per next locale (de, tr, pl, ar, es) before
  it ships; RTL layout for ar checked on a device.

## Places, photo and settings (S12, S17)

Same as above: done by TestFlight testers with `docs/qa/testflight-phone-checklist.md`.

- [ ] First place in 30 seconds (REQ-PLC-001, T084): from a fresh install, a place added and its sky
  shown within 30 seconds, with no permission dialog on the way.
- [ ] Place photo (REQ-PLC-006, T113): the photo shows in the sky panel, Their day, the small and
  medium widgets and StandBy, not on the sky card; removing it clears every surface.
- [ ] Send feedback (REQ-SET-001, T117): a mail draft with the app and iOS versions, nothing else
  attached; the row is hidden without a mail app.
