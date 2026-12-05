# S02 tasks: sky-model-reference

Sprint plan: `../../sprint-plan.md#sprint-s02-sky-model-reference` · Layer 2 · 14h

<tasks sprint="S02">
  <task id="T007" type="docs">
    <title>Resolve the 6 sky-model spec gaps</title>
    <depends></depends>
    <files>/docs/sky-model.md</files>
    <acceptance>Defines horizon colour rule, colour space for desaturate/darken/lighten, band interpolation points, sun_x formula, moon algorithm, sRGB rounding. Each decision has a one-line rationale. Product owner sign-off recorded.</acceptance>
  </task>
  <task id="T008" type="test">
    <title>Solar position tests against NOAA reference values</title>
    <depends></depends>
    <reqs>REQ-DAY-001</reqs>
    <files>/packages/sky-model/test/sun.test.ts</files>
    <acceptance>Altitude/azimuth within 0.05°, sunrise/sunset within 2 min for Cebu, Kraków, Quito, Reykjavík on fixed dates (values copied from NOAA calculator, source noted); Tromsø polar day and night detected.</acceptance>
  </task>
  <task id="T009" type="impl">
    <title>Implement NOAA solar position and sun events</title>
    <depends>T008</depends>
    <files>/packages/sky-model/src/sun.ts</files>
    <acceptance>T008 passes; pure functions, no dependencies, Double precision only.</acceptance>
  </task>
  <task id="T010" type="test">
    <title>Moon altitude and phase tests</title>
    <depends>T007</depends>
    <files>/packages/sky-model/test/moon.test.ts</files>
    <acceptance>Full moon dates in 2026–2027 give phase 0.5 ± 0.02; altitude sign matches published moonrise/moonset for Sydney on the sydney_clear_night_full_moon date.</acceptance>
  </task>
  <task id="T011" type="impl">
    <title>Implement moon position and phase</title>
    <depends>T010</depends>
    <files>/packages/sky-model/src/moon.ts</files>
    <acceptance>T010 passes.</acceptance>
  </task>
  <task id="T012" type="test">
    <title>Gradient and modifier table tests</title>
    <depends>T007</depends>
    <reqs>REQ-SKY-001</reqs>
    <files>/packages/sky-model/test/sky.test.ts</files>
    <acceptance>One case per altitude band and band boundary; one case per §8.3 modifier including the rain-vs-snow exclusion and fog codes 45/48; overlays sorted in contract order.</acceptance>
  </task>
  <task id="T013" type="impl">
    <title>Implement OKLab gradient engine and modifiers</title>
    <depends>T009, T011, T012</depends>
    <files>/packages/sky-model/src/oklab.ts, /packages/sky-model/src/sky.ts, /packages/sky-model/src/index.ts</files>
    <acceptance>T012 passes; 100% branch coverage on modifiers; output shape equals sky-fixture.v1 `expected`.</acceptance>
  </task>
  <task id="T014" type="impl">
    <title>Fixture generator for the 12 required cases</title>
    <depends>T013</depends>
    <files>/tools/gen-sky-fixtures.ts, /fixtures/sky/*.json (12)</files>
    <acceptance>All 12 names from §8.4 present; inputs chosen to actually exercise the named condition; files schema-valid; re-running produces no diff (CI check).</acceptance>
  </task>
  <task id="T015" type="manual">
    <title>Visual review contact sheet</title>
    <depends>T014</depends>
    <files>/tools/render-contact-sheet.ts, /docs/qa/sky-contact-sheet.png</files>
    <acceptance>PNG of all 12 skies reviewed by product owner; sign-off line in /docs/qa-checklist.md.</acceptance>
  </task>
</tasks>
