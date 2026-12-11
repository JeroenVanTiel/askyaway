# S03 tasks: city-index

Sprint plan: `../../sprint-plan.md#sprint-s03-city-index` · Layer 2 · 10h

<tasks sprint="S03">
  <task id="T016" type="test">
    <title>Golden search fixture</title>
    <depends></depends>
    <reqs>REQ-PLC-002</reqs>
    <files>/fixtures/city-search.json</files>
    <acceptance>At least 15 query → expected-top-ids cases, including "Vanc" → [6173331, 5814616], "krakow", "tromso", "paramar", "cebu", a nl exonym (e.g. "Keulen" → Köln) and an empty-result case. Ids verified against geonames.org.</acceptance>
  </task>
  <task id="T017" type="impl">
    <title>Index build script from GeoNames cities1000</title>
    <depends></depends>
    <files>/tools/city-index/build.ts, /tools/city-index/README.md</files>
    <acceptance>Downloads cities1000 + admin1CodesASCII + selected alternateNames (en, nl, de, native); outputs city-index.v1 raw and .gz; validates against schema; prints row count and gz size. Download is cached and checksummed.</acceptance>
  </task>
  <task id="T018" type="test">
    <title>Reference search tests run the golden fixture</title>
    <depends>T016</depends>
    <files>/packages/city-search/test/search.test.ts</files>
    <acceptance>Fails until T019 lands; also asserts no network access (fetch stubbed to throw).</acceptance>
  </task>
  <task id="T019" type="impl">
    <title>Reference search implementation</title>
    <depends>T017, T018</depends>
    <files>/packages/city-search/src/index.ts</files>
    <acceptance>T018 passes; ranking as in contract x-search; returns city, admin1/country and tz so callers can show local time; query of 4 chars over full index &lt; 20 ms in Node.</acceptance>
  </task>
  <task id="T020" type="docs">
    <title>Record size trade-off decision</title>
    <depends>T019</depends>
    <files>/tools/city-index/README.md</files>
    <acceptance>Gz size with and without alternate names recorded; chosen option stated against the ≤ 4 MB target.</acceptance>
  </task>
</tasks>
