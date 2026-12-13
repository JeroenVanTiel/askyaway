# S13 tasks: android-foundation

Sprint plan: `../../sprint-plan.md#sprint-s13-android-foundation` · Layer 7 · 16h
**Gated**: do not start until the M3 stop rule says continue (spec §11).

**Gate override (2026-12-13)**: the owner decided to start S13 before the M3 result is in. The
M3 test still runs; if its stop rule says stop, Android work pauses there.

<tasks sprint="S13">
  <task id="T087" type="config">
    <title>Gradle project: app, widget, core module</title>
    <depends></depends>
    <files>/android/settings.gradle.kts, /android/core, /android/app</files>
    <acceptance>minSdk 26; Compose; JUnit runs in CI; /fixtures copied as test resources; dependency-check task in CI (§9).</acceptance>
  </task>
  <task id="T088" type="test">
    <title>Sky fixture and city search conformance tests (Kotlin)</title>
    <depends>T087</depends>
    <reqs>REQ-SKY-001, REQ-PLC-002</reqs>
    <files>/android/core/src/test/kotlin/SkyFixtureTest.kt, CitySearchTest.kt</files>
    <acceptance>Same files and tolerances as TypeScript and Swift; fail until T089/T090.</acceptance>
  </task>
  <task id="T089" type="impl">
    <title>Kotlin port of the sky model</title>
    <depends>T088</depends>
    <files>/android/core/src/main/kotlin/sky/*.kt</files>
    <acceptance>All 12 fixtures pass.</acceptance>
  </task>
  <task id="T090" type="impl">
    <title>Kotlin city index and search</title>
    <depends>T088</depends>
    <files>/android/core/src/main/kotlin/citysearch/*.kt</files>
    <acceptance>Golden tests pass offline.</acceptance>
  </task>
  <task id="T091" type="impl">
    <title>Place-file models, cache, fetch policy, place store</title>
    <depends>T087</depends>
    <reqs>REQ-SKY-004, REQ-PLC-004</reqs>
    <files>/android/core/src/main/kotlin/placefile/*.kt, places/*.kt</files>
    <acceptance>Ports of T057–T059 tests pass; Auto Backup includes places; requests contain only city_id.</acceptance>
  </task>
</tasks>
