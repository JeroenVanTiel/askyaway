# S06 tasks: pipeline-moments

Sprint plan: `../../sprint-plan.md#sprint-s06-pipeline-moments` · Layer 4 · 18h

<tasks sprint="S06">
  <task id="T036" type="test">
    <title>Moment rule fixture tests (trigger and non-trigger per rule)</title>
    <depends></depends>
    <reqs>REQ-MOM-001</reqs>
    <files>/pipeline/test/moments/*.test.ts, /pipeline/test/moments/fixtures/*.json</files>
    <acceptance>7 rules × at least 2 cases; heat_wave 3-day and cold_snap 2-day windows starting within 48h; storm 90 km/h edge; earthquake radius edges (M5.0 at 150 km, M4.0 at 50 km); 7-day dedupe, earthquake exempt.</acceptance>
  </task>
  <task id="T037" type="impl">
    <title>Moment rule engine</title>
    <depends>T036</depends>
    <files>/pipeline/src/moments/*.ts</files>
    <acceptance>T036 passes; moment ids deterministic (city_id + type + date) so retries do not duplicate.</acceptance>
  </task>
  <task id="T038" type="impl">
    <title>Per-city event log with historical snowfall fallback</title>
    <depends>T037</depends>
    <files>/pipeline/src/event-log.ts</files>
    <acceptance>Log in R2; trimmed to 130 days; first_snow uses Open-Meteo historical API until log age ≥ 120 days (unit test with mocked archive).</acceptance>
  </task>
  <task id="T039" type="test">
    <title>FCM sender payload test</title>
    <depends></depends>
    <reqs>REQ-MOM-002</reqs>
    <files>/pipeline/test/fcm.test.ts</files>
    <acceptance>Payload validates against push-payload.v1 with additionalProperties false; topic is city_&lt;id&gt;; no notification block (data-only); severe sets high priority.</acceptance>
  </task>
  <task id="T040" type="impl">
    <title>FCM HTTP v1 sender</title>
    <depends>T039</depends>
    <files>/pipeline/src/fcm.ts</files>
    <acceptance>T039 passes; OAuth token from service account secret, cached until expiry.</acceptance>
  </task>
  <task id="T041" type="impl">
    <title>Cron jobs: refresh_active_cities, earthquake_watch, prune</title>
    <depends>T038, T040</depends>
    <files>/pipeline/src/cron/*.ts, /pipeline/wrangler.toml</files>
    <acceptance>Schedules per §7.2; refresh fans out via Queue in batches; earthquake_watch uses haversine against active cities; prune removes cities idle 30 days; each job has an integration test with mocked upstreams.</acceptance>
  </task>
  <task id="T042" type="impl">
    <title>GDACS adapter behind hazards_gdacs flag</title>
    <depends>T037</depends>
    <files>/pipeline/src/hazards/gdacs.ts</files>
    <acceptance>Flag default off; test shows no GDACS fetch when off; orange/red polygon containment test when on.</acceptance>
  </task>
  <task id="T043" type="impl">
    <title>Upstream call counters in /v1/health</title>
    <depends>T041</depends>
    <reqs>NFR-003, NFR-004</reqs>
    <files>/pipeline/src/metrics.ts</files>
    <acceptance>Daily aggregate counts per upstream in KV; no per-client data; exposed as upstream_calls_today.</acceptance>
  </task>
  <task id="T044" type="manual">
    <title>M0 exit run: 500 sample cities on staging</title>
    <depends>T041, T043</depends>
    <files>/tools/m0-run.ts, /docs/nfr-results.md</files>
    <acceptance>500 cities requested, all place files build and validate; run duration and upstream call totals recorded; projected monthly cost compared to NFR-003.</acceptance>
  </task>
</tasks>
