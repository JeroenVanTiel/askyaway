# S10 tasks: ios-widgets

Sprint plan: `../../sprint-plan.md#sprint-s10-ios-widgets` · Layer 4 · 14h

<tasks sprint="S10">
  <task id="T068" type="test">
    <title>Timeline provider tests</title>
    <depends></depends>
    <reqs>REQ-SKY-003, NFR-006</reqs>
    <files>/ios/MeanwhileWidget/Tests/TimelineTests.swift</files>
    <acceptance>96 entries at 15-minute steps from one cached place file; reload policy no earlier than 1 hour; with injected clock 12h ahead and no network, local time and sun-based gradient match the sky model.</acceptance>
  </task>
  <task id="T069" type="impl">
    <title>Timeline provider</title>
    <depends>T068</depends>
    <files>/ios/MeanwhileWidget/Provider.swift</files>
    <acceptance>T068 passes; reads cache from the app group; hourly weather picked by nearest hour.</acceptance>
  </task>
  <task id="T070" type="impl">
    <title>Place selection App Intent</title>
    <depends></depends>
    <files>/ios/MeanwhileWidget/SelectPlaceIntent.swift</files>
    <acceptance>Widget configuration lists stored places by display name; names never leave the device.</acceptance>
  </task>
  <task id="T071" type="impl">
    <title>Widget views for 4 families</title>
    <depends>T069, T070</depends>
    <files>/ios/MeanwhileWidget/Views/*.swift</files>
    <acceptance>systemSmall, systemMedium, accessoryRectangular, accessoryCircular; snapshot tests per family; lock-screen families consult a TierProvider protocol (stub returns premium until S11).</acceptance>
  </task>
  <task id="T072" type="manual">
    <title>Widget memory and budget check on device</title>
    <depends>T071</depends>
    <files>/docs/nfr-results.md</files>
    <acceptance>Widget memory below WidgetKit limit for all families; reload count over 24h logged ≤ 24.</acceptance>
  </task>
</tasks>
