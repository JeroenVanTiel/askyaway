# S15 tasks: ios-app-shell

Sprint plan: `../../sprint-plan.md#sprint-s15-ios-app-shell` · Layer 4 · 6h
**Requires macOS** (Xcode 16+). Split out of the original S08 on 2026-12-06.

<tasks sprint="S15">
  <task id="T100" type="config">
    <title>Xcode project: app and widget extension on MeanwhileCore</title>
    <depends></depends>
    <files>/ios/Meanwhile.xcodeproj, /ios/Meanwhile/, /ios/MeanwhileWidget/</files>
    <acceptance>iOS 17 deployment target; both targets link MeanwhileCore; app group shared container passed to the core cache; `xcodebuild test` runs on a simulator in a macOS CI job; MeanwhileCore tests also pass on macOS.</acceptance>
  </task>
  <task id="T059" type="impl">
    <title>On-device place store</title>
    <depends>T100</depends>
    <reqs>REQ-PLC-004</reqs>
    <files>/ios/Meanwhile/Places/*.swift</files>
    <acceptance>Stores name, optional photo, city_id, waking window, order, created_at; included in OS backup, excluded from any sync API; unit tests for CRUD and reorder.</acceptance>
  </task>
  <task id="T101" type="impl">
    <title>String Catalog generated from /docs/strings</title>
    <depends>T100</depends>
    <reqs>NFR-007</reqs>
    <files>/tools/gen-xcstrings.ts, /ios/Meanwhile/Localizable.xcstrings</files>
    <acceptance>Generated, not hand-edited; nl and en; CI fails if the catalog is out of date.</acceptance>
  </task>
  <task id="T102" type="manual">
    <title>Measure city search on iPhone 12</title>
    <depends>T100</depends>
    <files>/docs/nfr-results.md</files>
    <acceptance>4-char query &lt; 30 ms on iPhone 12, index loaded off the main thread; result recorded.</acceptance>
  </task>
</tasks>
