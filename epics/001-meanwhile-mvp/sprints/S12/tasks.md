# S12 tasks: integration-privacy-release-readiness

Sprint plan: `../../sprint-plan.md#sprint-s12-integration-privacy-release-readiness` · Layer 6 · 14h

<tasks sprint="S12">
  <task id="T081" type="test">
    <title>End-to-end moment flow on staging</title>
    <depends></depends>
    <files>/tools/e2e/moment-flow.md, /ios/MeanwhileUITests/E2EMomentTests.swift</files>
    <acceptance>Staging pipeline with a forced test moment → FCM topic → device notification text built locally → sky card → link opens /s/&lt;city_id&gt; on staging web showing the same city.</acceptance>
  </task>
  <task id="T082" type="manual">
    <title>Network capture of a full session</title>
    <depends>T081</depends>
    <reqs>REQ-PLC-001, §14</reqs>
    <files>/docs/qa/network-capture.md</files>
    <acceptance>Proxy capture (e.g. mitmproxy) of install → onboarding → add place → push → share shows only place-file GETs, FCM and App Store traffic; the display name appears in no request.</acceptance>
  </task>
  <task id="T083" type="docs">
    <title>Privacy policy nl/en</title>
    <depends></depends>
    <files>/docs/privacy.md, /docs/privacy.nl.md</files>
    <acceptance>Matches §9 data inventory; FCM disclosure; linked from app settings and web footer.</acceptance>
  </task>
  <task id="T084" type="docs">
    <title>QA checklist and NFR results complete</title>
    <depends>T082</depends>
    <files>/docs/qa-checklist.md, /docs/nfr-results.md</files>
    <acceptance>All manual REQ items signed off (incl. REQ-PLC-001 30-second timing); NFR-001..007 each have a measured value or an explicit not-yet-measured note.</acceptance>
  </task>
  <task id="T085" type="impl">
    <title>M3 opt-in check-in</title>
    <depends></depends>
    <files>/ios/Meanwhile/Views/CheckIn.swift</files>
    <acceptance>Day-7 and day-30 one-tap anonymous questions (widget still in use? sent a sky card?); off by default until opted in; no identifiers sent; result path agreed with owner (e.g. a pre-filled anonymous form link).</acceptance>
  </task>
  <task id="T086" type="config">
    <title>TestFlight build and CI gate</title>
    <depends>T084, T085</depends>
    <files>.github/workflows/ios-release.yml</files>
    <acceptance>All automated REQ tests green across packages, pipeline, web, iOS; archive uploaded to TestFlight; App Privacy answers drafted per §9.</acceptance>
  </task>
</tasks>
