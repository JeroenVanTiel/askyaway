# S01 tasks: contracts-and-scaffold

Sprint plan: `../../sprint-plan.md#sprint-s01-contracts-and-scaffold` · Layer 1 · 6h
Type key: `test` = write failing test first, `impl` = make it pass, `config`, `docs`, `manual`.

<tasks sprint="S01">
  <task id="T001" type="config">
    <title>Create monorepo layout from spec §4</title>
    <depends></depends>
    <files>/schemas, /fixtures/sky, /fixtures/place-files, /data, /pipeline, /web, /ios, /android, /docs, /tools, /packages, package.json (npm workspaces)</files>
    <acceptance>Directories exist with README stubs; `npm ci` succeeds at root; existing /src left untouched.</acceptance>
  </task>
  <task id="T002" type="test">
    <title>CI check: all schemas compile and examples validate</title>
    <depends>T001</depends>
    <files>/tools/validate-schemas.ts, .github/workflows/ci.yml</files>
    <acceptance>Fails while /schemas is empty; uses Ajv draft 2020-12; validates every /fixtures/place-files/*.json against place-file.v1 and asserts size &lt; 24000 bytes.</acceptance>
  </task>
  <task id="T003" type="impl">
    <title>Publish the six locked contracts to /schemas</title>
    <depends>T002</depends>
    <files>/schemas/*.json, /schemas/pipeline-v1.yaml</files>
    <acceptance>Byte-identical copies of epics/001-meanwhile-mvp/contracts/*; T002 schema compile passes; OpenAPI lints clean (redocly or spectral).</acceptance>
  </task>
  <task id="T004" type="impl">
    <title>Hand-write 3 sample place files</title>
    <depends>T003</depends>
    <reqs>REQ-SKY-001, REQ-DAY-004</reqs>
    <files>/fixtures/place-files/cebu.json, krakow.json, tromso-polar-night.json</files>
    <acceptance>Validate against place-file.v1; Kraków includes snowfall and a PL holiday; Tromsø sun entries have polar=night with null sunrise/sunset.</acceptance>
  </task>
  <task id="T005" type="test">
    <title>CI check: string catalogues have identical keys</title>
    <depends>T001</depends>
    <reqs>NFR-007</reqs>
    <files>/tools/check-strings.ts</files>
    <acceptance>Fails when a key exists in en.json but not nl.json or vice versa.</acceptance>
  </task>
  <task id="T006" type="impl">
    <title>Seed string catalogues and key conventions</title>
    <depends>T005</depends>
    <reqs>NFR-007, REQ-ONB-001</reqs>
    <files>/docs/strings/en.json, /docs/strings/nl.json, /docs/strings/README.md</files>
    <acceptance>Prefixes wx., moment., day., badge., onb., set., pay. documented; onboarding copy present in both locales; T005 passes.</acceptance>
  </task>
</tasks>
