# S09 tasks: ios-live-sky-and-their-day

Sprint plan: `../../sprint-plan.md#sprint-s09-ios-live-sky-and-their-day` · Layer 4 · 22h

<tasks sprint="S09">
  <task id="T060" type="test">
    <title>Call window and badge table tests</title>
    <depends></depends>
    <reqs>REQ-DAY-002, REQ-DAY-003</reqs>
    <files>/ios/MeanwhileCore/Tests/CallWindowTests.swift</files>
    <acceptance>Amsterdam/Cebu at 2026-11-29T16:40+01:00 → 07:00–16:00 home time on 2026-11-30; no-overlap returns next overlap; DST cases on 2027-03-28 and 2027-10-31 for Europe; badge table covers good/early/late/none and edited waking windows.</acceptance>
  </task>
  <task id="T061" type="impl">
    <title>Call window and badge logic</title>
    <depends>T060</depends>
    <files>/ios/MeanwhileCore/Sources/Day/CallWindow.swift</files>
    <acceptance>T060 passes; pure functions with injected clock and time zones.</acceptance>
  </task>
  <task id="T062" type="impl">
    <title>Sky panel and main screen</title>
    <depends>T061</depends>
    <reqs>REQ-SKY-001, REQ-SKY-002, REQ-SKY-004, NFR-005</reqs>
    <files>/ios/Meanwhile/Views/SkyPanel.swift, /ios/Meanwhile/Views/MainScreen.swift</files>
    <acceptance>Snapshot tests for the 12 fixtures; status line from summary_key; tabular HH:mm; °C/°F; stale label; VoiceOver label "Name, City, HH:mm, N degrees, summary"; text scrim meets AA.</acceptance>
  </task>
  <task id="T063" type="impl">
    <title>Their day screen</title>
    <depends>T061</depends>
    <reqs>REQ-DAY-001, REQ-DAY-002, REQ-DAY-004</reqs>
    <files>/ios/Meanwhile/Views/TheirDay.swift</files>
    <acceptance>24h daylight band with labelled sunrise/sunset; 4 tiles at 6h steps; call window line; next 3 days within 60 days; suppressed-moment lines slot (filled in S11).</acceptance>
  </task>
  <task id="T064" type="impl">
    <title>Onboarding flow and widget prompt</title>
    <depends>T062</depends>
    <reqs>REQ-ONB-001, REQ-ONB-002, REQ-PLC-001</reqs>
    <files>/ios/Meanwhile/Views/Onboarding/*.swift</files>
    <acceptance>UI test: fresh install → name + city → live preview → "Show their sky" with no permission dialog; home city from TimeZone.current; widget explainer with "Later".</acceptance>
  </task>
  <task id="T065" type="impl">
    <title>Settings and About with attribution</title>
    <depends>T062</depends>
    <reqs>REQ-SET-001</reqs>
    <files>/ios/Meanwhile/Views/Settings/*.swift</files>
    <acceptance>Home city, unit, default and per-place waking window, per-type notification toggles (wired in S11), restore purchases placeholder, About with Open-Meteo, MET Norway, GeoNames, Nager.Date attribution, privacy policy link.</acceptance>
  </task>
  <task id="T066" type="test">
    <title>Accessibility and layout checks</title>
    <depends>T062, T063, T064, T065</depends>
    <reqs>NFR-005, NFR-007</reqs>
    <files>/ios/MeanwhileUITests/AccessibilityTests.swift</files>
    <acceptance>Snapshot at accessibility XXXL (≈200%) without truncation of time/temperature; RTL pseudo-locale snapshot; every sky panel has an accessibility label.</acceptance>
  </task>
  <task id="T067" type="manual">
    <title>Measure cold start on iPhone 12</title>
    <depends>T062</depends>
    <reqs>NFR-001</reqs>
    <files>/docs/nfr-results.md</files>
    <acceptance>Main screen with cached data visible &lt; 1.0 s, measured with Instruments; result recorded.</acceptance>
  </task>
</tasks>
