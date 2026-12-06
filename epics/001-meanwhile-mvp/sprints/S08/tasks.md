# S08 tasks: ios-core

Sprint plan: `../../sprint-plan.md#sprint-s08-ios-core` · Layer 3 · 14h
Build host: Windows or macOS (`swift test`). No Apple-only frameworks in this package.
The Xcode project, place store and localisation moved to S15 (requires macOS).

<tasks sprint="S08">
  <task id="T052" type="config">
    <title>MeanwhileCore Swift package and CI job</title>
    <depends></depends>
    <files>/ios/MeanwhileCore/Package.swift, /ios/MeanwhileCore/README.md, .github/workflows/ci.yml</files>
    <acceptance>swift-tools-version 5.10, Swift 5 language mode, platforms iOS 17 / macOS 14; Foundation only (anything else behind #if canImport); /fixtures copied or symlinked as test resources by a script, not duplicated by hand; `swift build` and `swift test` pass on Windows; CI gets a Windows `swift test` job.</acceptance>
  </task>
  <task id="T053" type="test">
    <title>Sky fixture conformance tests (Swift)</title>
    <depends>T052</depends>
    <reqs>REQ-SKY-001</reqs>
    <files>/ios/MeanwhileCore/Tests/MeanwhileCoreTests/SkyFixtureTests.swift</files>
    <acceptance>Loads all /fixtures/sky/*.json and compares with the fixture tolerances; fails until T054.</acceptance>
  </task>
  <task id="T054" type="impl">
    <title>Swift port of the sky model</title>
    <depends>T053</depends>
    <files>/ios/MeanwhileCore/Sources/MeanwhileCore/Sky/*.swift</files>
    <acceptance>T053 passes for all 12 fixtures; follows /docs/sky-model.md exactly (including rounding).</acceptance>
  </task>
  <task id="T055" type="test">
    <title>City search golden tests (Swift)</title>
    <depends>T052</depends>
    <reqs>REQ-PLC-002</reqs>
    <files>/ios/MeanwhileCore/Tests/MeanwhileCoreTests/CitySearchTests.swift</files>
    <acceptance>Runs /fixtures/city-search.json against /data/city-index.v1.json.gz; no URLSession use.</acceptance>
  </task>
  <task id="T056" type="impl">
    <title>Swift city index loader and search</title>
    <depends>T055</depends>
    <files>/ios/MeanwhileCore/Sources/MeanwhileCore/CitySearch/*.swift</files>
    <acceptance>T055 passes; loader takes already-decompressed Data (gunzip is the app's job); 4-char query time recorded on the dev machine (device measurement is in S15).</acceptance>
  </task>
  <task id="T057" type="test">
    <title>Place-file models and fetch policy tests</title>
    <depends>T052</depends>
    <reqs>REQ-SKY-004, REQ-PLC-004</reqs>
    <files>/ios/MeanwhileCore/Tests/MeanwhileCoreTests/PlaceFileTests.swift</files>
    <acceptance>All /fixtures/place-files decode; refetch when cache &gt; 3h, on foreground, on push for that city; stale label when generated_at &gt; 12h; request URL contains only city_id.</acceptance>
  </task>
  <task id="T058" type="impl">
    <title>Codable models, cache and fetcher</title>
    <depends>T057</depends>
    <files>/ios/MeanwhileCore/Sources/MeanwhileCore/PlaceFile/*.swift</files>
    <acceptance>T057 passes; cache directory injected (the app passes the app-group container in S15); HTTP behind a protocol so tests never hit the network.</acceptance>
  </task>
</tasks>
