# S16 tasks: ios-reach-and-reminders

Sprint plan: `../../sprint-plan.md#sprint-s16-ios-reach-and-reminders` · Layer 7 · 16h

Added 2026-12-08 after a competitor review (owner decision): features the closest App Store
competitors have that fit the non-goals. New copy keys in `/docs/strings` need owner approval
before they are added (propose key, en and nl text first).

<tasks sprint="S16">
  <task id="T103" type="test">
    <title>Awake reminder and offset-change notice scheduling tests</title>
    <depends></depends>
    <reqs>REQ-DAY-006, REQ-DAY-007</reqs>
    <files>/ios/MeanwhileCore/Tests/MeanwhileCoreTests/LocalNoticeTests.swift</files>
    <acceptance>Awake reminder: one notification at the call-window start, at most one per place per day, none inside the home sleeping hours, off by default, DST dates as REQ-DAY-002. Offset change: Their day line from 7 days before, one notification 2 days before at 09:00 home time; Amsterdam vs Cebu, New York and Sydney cases; not counted against the moment quota.</acceptance>
  </task>
  <task id="T104" type="impl">
    <title>Awake reminders and offset-change notices</title>
    <depends>T103</depends>
    <reqs>REQ-DAY-006, REQ-DAY-007, REQ-SET-001</reqs>
    <files>/ios/MeanwhileCore/Sources/MeanwhileCore/Reminders/*.swift, /ios/Meanwhile/Views/*.swift</files>
    <acceptance>T103 passes; local notifications only, scheduled alongside the important-day reminders and rescheduled on the same triggers; per-place toggle in place settings; offset-change line in Their day; permission timing per REQ-MOM-004.</acceptance>
  </task>
  <task id="T105" type="impl">
    <title>StandBy rendering for small and medium widgets</title>
    <depends></depends>
    <reqs>REQ-SKY-005</reqs>
    <files>/ios/MeanwhileKit/Widget/Views/*.swift, /ios/MeanwhileWidgetTests/*.swift</files>
    <acceptance>Snapshot tests of both families in the StandBy and night-mode rendering contexts; sky full-bleed, text contrast per NFR-005; manual device check recorded in /docs/qa-checklist.md.</acceptance>
  </task>
  <task id="T106" type="test">
    <title>App Intent result tests</title>
    <depends></depends>
    <reqs>REQ-SYS-001</reqs>
    <files>/ios/MeanwhileTests/PlaceIntentTests.swift</files>
    <acceptance>"What time is it at place", "Is it a good time to call place" and "Show place's sky" return the expected dialog and value for the seeded fixture places, offline, and for a place without a cached place file.</acceptance>
  </task>
  <task id="T107" type="impl">
    <title>Siri, Shortcuts and Spotlight intents</title>
    <depends>T106</depends>
    <reqs>REQ-SYS-001</reqs>
    <files>/ios/MeanwhileKit/Intents/*.swift, /ios/Meanwhile/Intents/*.swift</files>
    <acceptance>T106 passes; App Shortcuts phrases in nl and en; place entity backed by the on-device store (shared with the widget's place picker); nothing leaves the device.</acceptance>
  </task>
  <task id="T108" type="impl">
    <title>Control Center and Lock Screen control</title>
    <depends>T107</depends>
    <reqs>REQ-SYS-002</reqs>
    <files>/ios/MeanwhileWidget/Controls/*.swift</files>
    <acceptance>iOS 18+ control opens the chosen place; deleted place falls back to the first place; builds and runs unchanged on iOS 17.</acceptance>
  </task>
  <task id="T109" type="impl">
    <title>Family Sharing entitlement</title>
    <depends></depends>
    <reqs>REQ-PAY-003</reqs>
    <files>/ios/Meanwhile/Meanwhile.storekit, /ios/Meanwhile/Store/*.swift, /ios/MeanwhileTests/StoreTests.swift</files>
    <acceptance>Family Sharing on for all three products in the StoreKit configuration; a family-shared transaction grants premium; revocation returns to free with the REQ-PLC-003 lock state. App Store Connect switch is an owner task (blocked item until the app record exists).</acceptance>
  </task>
  <task id="T110" type="config">
    <title>Locale pipeline for next_locales</title>
    <depends></depends>
    <reqs>REQ-LOC-001, NFR-007</reqs>
    <files>/tools/gen-xcstrings.swift, /docs/strings/*.json, /ios/MeanwhileTests/*.swift</files>
    <acceptance>Catalog generator and key-completeness check accept any locale file in /docs/strings; RTL snapshot tests for ar (main screen, Their day, widgets) using pseudo-localised strings until real translations exist. Drafting and native-speaker review of de, tr, pl, ar, es are owner tasks (manual sign-off), not part of this task.</acceptance>
  </task>
</tasks>
