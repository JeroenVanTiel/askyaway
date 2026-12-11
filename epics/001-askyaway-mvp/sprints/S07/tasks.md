# S07 tasks: web

Sprint plan: `../../sprint-plan.md#sprint-s07-web` · Layer 3 · 16h

<tasks sprint="S07">
  <task id="T045" type="config">
    <title>Static site scaffold on Cloudflare Pages</title>
    <depends></depends>
    <files>/web/*, /web/playwright.config.ts</files>
    <acceptance>Astro (or Vite) builds; nl and en routes; strings loaded from /docs/strings; Playwright runs in CI.</acceptance>
  </task>
  <task id="T046" type="test">
    <title>Visual regression for the 12 sky fixtures</title>
    <depends>T045</depends>
    <reqs>REQ-SKY-001</reqs>
    <files>/web/tests/sky-fixtures.spec.ts</files>
    <acceptance>Test page renders each fixture's `expected` output; screenshot baselines approved after T015 contact sheet sign-off.</acceptance>
  </task>
  <task id="T047" type="impl">
    <title>Sky renderer component</title>
    <depends>T046</depends>
    <files>/web/src/components/Sky.*</files>
    <acceptance>T046 passes; draws gradient, horizon and all 8 overlays; uses the S02 package, no duplicated sky logic.</acceptance>
  </task>
  <task id="T048" type="test">
    <title>Privacy and performance tests</title>
    <depends>T045</depends>
    <files>/web/tests/privacy.spec.ts, /web/lighthouserc.json</files>
    <acceptance>No cookies after load; no requests to hosts other than own domain and data.&lt;domain&gt;; Lighthouse performance ≥ 90 on / and /s/:id.</acceptance>
  </task>
  <task id="T049" type="impl">
    <title>Landing page nl/en</title>
    <depends>T047, T048</depends>
    <files>/web/src/pages/[locale]/index.*</files>
    <acceptance>T048 passes for landing; text contrast WCAG 2.2 AA (axe check).</acceptance>
  </task>
  <task id="T050" type="impl">
    <title>/s/&lt;city_id&gt; sky card page</title>
    <depends>T047, T048</depends>
    <reqs>REQ-MOM-005</reqs>
    <files>/web/src/pages/s/[id].*</files>
    <acceptance>Fetches place file client-side (mocked to sample fixtures in tests); shows current sky, city, local time and store install links; 404 page for unknown ids; static OG image fallback.</acceptance>
  </task>
  <task id="T051" type="impl">
    <title>Desktop place view with offline city search</title>
    <depends>T047</depends>
    <files>/web/src/pages/[locale]/place.*</files>
    <acceptance>Lazy-loads city index; "Vanc" shows both Vancouvers with local time; no keystroke network requests (Playwright assertion).</acceptance>
  </task>
</tasks>
