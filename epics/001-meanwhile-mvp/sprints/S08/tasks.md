# S08 tasks: ios-foundation

Sprint plan: `../../sprint-plan.md#sprint-s08-ios-foundation` · Layer 3 · 18h

<tasks sprint="S08">
  <task id="T052" type="config">
    <title>Xcode project: app, widget extension, MeanwhileCore package</title>
    <depends></depends>
    <files>/ios/Meanwhile.xcodeproj, /ios/MeanwhileCore/Package.swift</files>
    <acceptance>iOS 17 deployment target; app group shared container for app and widget; xcodebuild test runs in CI (macOS runner); fixtures from /fixtures copied as test resources.</acceptance>
  </task>
  <task id="T053" type="test">
    <title>Sky fixture conformance tests (Swift)</title>
    <depends>T052</depends>
    <reqs>REQ-SKY-001</reqs>
    <files>/ios/MeanwhileCore/Tests/SkyFixtureTests.swift</files>
    <acceptance>Loads all /fixtures/sky/*.json and compares with the fixture tolerances; fails until T054.</acceptance>
  </task>
  <task id="T054" type="impl">
    <title>Swift port of the sky model</title>
    <depends>T053</depends>
    <files>/ios/MeanwhileCore/Sources/Sky/*.swift</files>
    <acceptance>T053 passes for all 12 fixtures; follows /docs/sky-model.md rounding rule.</acceptance>
  </task>
  <task id="T055" type="test">
    <title>City search golden tests (Swift)</title>
    <depends>T052</depends>
    <reqs>REQ-PLC-002</reqs>
    <files>/ios/MeanwhileCore/Tests/CitySearchTests.swift</files>
    <acceptance>Runs /fixtures/city-search.json against the bundled index; no URLSession use.</acceptance>
  </task>
  <task id="T056" type="impl">
    <title>Swift city index loader and search</title>
    <depends>T055</depends>
    <files>/ios/MeanwhileCore/Sources/CitySearch/*.swift</files>
    <acceptance>T055 passes; index loaded lazily off main thread; 4-char query &lt; 30 ms on iPhone 12 (measured).</acceptance>
  </task>
  <task id="T057" type="test">
    <title>Place-file models and fetch policy tests</title>
    <depends>T052</depends>
    <reqs>REQ-SKY-004, REQ-PLC-004</reqs>
    <files>/ios/MeanwhileCore/Tests/PlaceFileTests.swift</files>
    <acceptance>All /fixtures/place-files decode; refetch when cache &gt; 3h, on foreground, on push for that city; stale label when generated_at &gt; 12h; request URL contains only city_id.</acceptance>
  </task>
  <task id="T058" type="impl">
    <title>Codable models, cache and fetcher</title>
    <depends>T057</depends>
    <files>/ios/MeanwhileCore/Sources/PlaceFile/*.swift</files>
    <acceptance>T057 passes; cache in app group container so the widget reads it.</acceptance>
  </task>
  <task id="T059" type="impl">
    <title>On-device place store</title>
    <depends>T052</depends>
    <reqs>REQ-PLC-004</reqs>
    <files>/ios/MeanwhileCore/Sources/Places/*.swift</files>
    <acceptance>Stores name, optional photo, city_id, waking window, order, created_at; included in OS backup, excluded from any sync API; unit tests for CRUD and reorder.</acceptance>
  </task>
</tasks>
