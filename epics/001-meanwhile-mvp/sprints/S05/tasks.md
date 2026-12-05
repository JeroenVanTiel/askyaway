# S05 tasks: pipeline-core

Sprint plan: `../../sprint-plan.md#sprint-s05-pipeline-core` · Layer 3 · 20h

<tasks sprint="S05">
  <task id="T026" type="config">
    <title>Worker project with R2, KV, Queues and secrets bindings</title>
    <depends></depends>
    <files>/pipeline/wrangler.toml, /pipeline/src/index.ts, /pipeline/vitest.config.ts</files>
    <acceptance>Miniflare/vitest-pool-workers test harness runs; secrets referenced by name only (OPEN_METEO_KEY, FCM_SERVICE_ACCOUNT); no secrets in repo (gitleaks in CI).</acceptance>
  </task>
  <task id="T027" type="test">
    <title>Weather adapter tests with recorded upstream responses</title>
    <depends>T026</depends>
    <reqs>NFR-004</reqs>
    <files>/pipeline/test/weather.test.ts, /pipeline/test/recordings/*.json</files>
    <acceptance>Open-Meteo and MET Norway recordings map to the same normalised shape; MET User-Agent asserted; Open-Meteo 5xx/timeout falls back to MET; exactly one upstream call per build.</acceptance>
  </task>
  <task id="T028" type="impl">
    <title>Open-Meteo and MET Norway adapters plus summary_key</title>
    <depends>T027</depends>
    <files>/pipeline/src/weather/*.ts, /pipeline/src/summary-key.ts</files>
    <acceptance>T027 passes; summary_key table covers every WMO code with day/night variants and every key exists in /docs/strings.</acceptance>
  </task>
  <task id="T029" type="test">
    <title>Days builder tests</title>
    <depends>T026</depends>
    <reqs>REQ-DAY-004</reqs>
    <files>/pipeline/test/days.test.ts</files>
    <acceptance>Subdivision holiday included only when admin1 matches (e.g. DE-BY holiday for München, not for Hamburg); important days merged; 60-day window; sorted by date.</acceptance>
  </task>
  <task id="T030" type="impl">
    <title>Nager.Date client and days builder</title>
    <depends>T029</depends>
    <files>/pipeline/src/days.ts</files>
    <acceptance>T029 passes; holiday responses cached per country-year in KV.</acceptance>
  </task>
  <task id="T031" type="test">
    <title>Place-file builder contract test</title>
    <depends>T028, T030</depends>
    <files>/pipeline/test/build.test.ts</files>
    <acceptance>Built files validate against place-file.v1, are &lt; 24000 bytes, contain 3 sun days computed with the S02 package, and include attribution strings.</acceptance>
  </task>
  <task id="T032" type="impl">
    <title>Place-file builder</title>
    <depends>T031</depends>
    <files>/pipeline/src/build.ts</files>
    <acceptance>T031 passes; build aborts (no write) if validation fails.</acceptance>
  </task>
  <task id="T033" type="test">
    <title>Endpoint tests against pipeline-v1.yaml</title>
    <depends>T026</depends>
    <reqs>REQ-PLC-004, REQ-SKY-004</reqs>
    <files>/pipeline/test/routes.test.ts</files>
    <acceptance>fresh → 200 cached; stale → 200 + rebuild enqueued; absent → sync build 200; build fails without stale → 503; non-numeric id → 400; unknown id → 404; headers per §7.1; /v1/health shape; route table has no non-GET routes; last_requested_at stored with date resolution only.</acceptance>
  </task>
  <task id="T034" type="impl">
    <title>Router, R2 storage, KV registry, city id set</title>
    <depends>T032, T033</depends>
    <files>/pipeline/src/routes.ts, /pipeline/src/registry.ts, /pipeline/src/city-ids.ts</files>
    <acceptance>T033 passes; city id set derived from S03 index at build time.</acceptance>
  </task>
  <task id="T035" type="manual">
    <title>Deploy to staging and measure latency</title>
    <depends>T034</depends>
    <reqs>NFR-002</reqs>
    <files>/docs/nfr-results.md</files>
    <acceptance>p95 cached &lt; 300 ms and sync build &lt; 3 s from an EU client, recorded with method.</acceptance>
  </task>
</tasks>
