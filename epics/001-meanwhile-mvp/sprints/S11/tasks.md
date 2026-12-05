# S11 tasks: ios-moments-and-paywall

Sprint plan: `../../sprint-plan.md#sprint-s11-ios-moments-and-paywall` · Layer 5 · 22h

<tasks sprint="S11">
  <task id="T073" type="test">
    <title>Moment rate limiter tests</title>
    <depends></depends>
    <reqs>REQ-MOM-003, REQ-PAY-002</reqs>
    <files>/ios/MeanwhileCore/Tests/MomentPolicyTests.swift</files>
    <acceptance>72h per place; free tier 1 normal per calendar month across places; premium unlimited but 72h still applies; severe always delivered, including free tier with quota exhausted; suppressed moments returned for display in Their day.</acceptance>
  </task>
  <task id="T074" type="impl">
    <title>Moment policy and local notification text</title>
    <depends>T073</depends>
    <reqs>REQ-MOM-002</reqs>
    <files>/ios/MeanwhileCore/Sources/Moments/*.swift</files>
    <acceptance>T073 passes; text built from strings + display name ("It is snowing where Lena is"); per-type toggles from settings respected (severe toggle still cannot be gated by tier).</acceptance>
  </task>
  <task id="T075" type="impl">
    <title>FCM topic subscription and payload handling</title>
    <depends>T074</depends>
    <files>/ios/Meanwhile/Push/*.swift</files>
    <acceptance>Subscribe/unsubscribe topic city_&lt;id&gt; on place add/remove; payload parsed per push-payload.v1, unknown fields rejected; push for a city triggers place-file refetch; push layer behind a protocol (OQ-05).</acceptance>
  </task>
  <task id="T076" type="impl">
    <title>Important-day reminders as local notifications</title>
    <depends>T074</depends>
    <reqs>REQ-DAY-005</reqs>
    <files>/ios/MeanwhileCore/Sources/Reminders/*.swift</files>
    <acceptance>Unit test: for each days entry with kind=important_day, schedules 3 days before and on the day at 09:00 home time; rescheduled on place-file refresh; free tier.</acceptance>
  </task>
  <task id="T077" type="impl">
    <title>Deferred notification permission</title>
    <depends>T075, T076</depends>
    <reqs>REQ-MOM-004</reqs>
    <files>/ios/Meanwhile/Push/PermissionCoordinator.swift</files>
    <acceptance>UI test: no prompt during onboarding; prompt appears only when the first moment or reminder is ready.</acceptance>
  </task>
  <task id="T078" type="impl">
    <title>Sky card screen and share</title>
    <depends>T074</depends>
    <reqs>REQ-MOM-005</reqs>
    <files>/ios/Meanwhile/Views/SkyCard.swift</files>
    <acceptance>Image rendered on device; headline; editable one-line message; ShareLink with https://&lt;domain&gt;/s/&lt;city_id&gt; only; unit test that the payload contains no display name unless typed.</acceptance>
  </task>
  <task id="T079" type="test">
    <title>StoreKit configuration tests</title>
    <depends></depends>
    <reqs>REQ-PAY-001, REQ-PLC-003</reqs>
    <files>/ios/Meanwhile/Meanwhile.storekit, /ios/MeanwhileTests/StoreTests.swift</files>
    <acceptance>3 products at the §6.5 prices; purchase, restore, expiry/downgrade; second place on free shows paywall and creates nothing; downgrade keeps places, first-created live, others locked.</acceptance>
  </task>
  <task id="T080" type="impl">
    <title>Paywall, entitlement and TierProvider</title>
    <depends>T079</depends>
    <files>/ios/Meanwhile/Store/*.swift, /ios/Meanwhile/Views/Paywall.swift</files>
    <acceptance>T079 passes; yearly shown first, then monthly and lifetime, renewal terms, restore; shown only on a premium action; TierProvider replaces the S10 stub; on-device Transaction verification only.</acceptance>
  </task>
</tasks>
