# S04 tasks: important-days

Sprint plan: `../../sprint-plan.md#sprint-s04-important-days` · Layer 2 · 10h

<tasks sprint="S04">
  <task id="T021" type="test">
    <title>Evaluator tests for every rule kind</title>
    <depends></depends>
    <files>/packages/important-days/test/evaluate.test.ts</files>
    <acceptance>Mother's Day 2027: NL May 9, GB Mar 7, FR May 30, MX May 10, PL May 26, EG Mar 21; orthodox Easter offset case; nth=-1 (last weekday) case; FR Pentecost collision moves to first Sunday of June (find a year 2026–2040 where it applies, or a synthetic test if none).</acceptance>
  </task>
  <task id="T022" type="impl">
    <title>Rule evaluator</title>
    <depends>T021</depends>
    <files>/packages/important-days/src/evaluate.ts, /packages/important-days/src/easter.ts</files>
    <acceptance>T021 passes; `daysInRange(country, from, to)` returns sorted entries shaped like place-file `days` items with kind=important_day.</acceptance>
  </task>
  <task id="T023" type="impl">
    <title>Compile rule table for 20 countries</title>
    <depends></depends>
    <files>/data/important-days.v1.json</files>
    <acceptance>Includes the seed rules from §7.3 plus Father's Day; covers NL, BE, DE, GB, IE, FR, PL, US, CA, AU, MX, PH, IN, TR, MA, SR, ID, BR, EG, JO (adjust with owner; prioritise diaspora origin countries for NL); every rule has source_url; schema-valid in CI.</acceptance>
  </task>
  <task id="T024" type="impl">
    <title>Name strings for important days</title>
    <depends>T023</depends>
    <files>/docs/strings/en.json, /docs/strings/nl.json</files>
    <acceptance>Every `key` in the table has day.&lt;key&gt; in both locales; S01 key-parity check passes.</acceptance>
  </task>
  <task id="T025" type="manual">
    <title>Verify each rule against its source</title>
    <depends>T023</depends>
    <files>/docs/qa-checklist.md</files>
    <acceptance>One checked line per rule with date verified and reviewer initials.</acceptance>
  </task>
</tasks>
