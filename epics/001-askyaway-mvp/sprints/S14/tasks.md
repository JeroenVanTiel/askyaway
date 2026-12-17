# S14 tasks: android-parity

Sprint plan: `../../sprint-plan.md#sprint-s14-android-parity` · Layer 8 · 36h
Split into three sprints when S13 lands if parallel workers are available (UI: T092–T094,
widgets: T095, moments and billing: T096–T098).

## Progress (2026-12-14)

- T092: panel model, caption keys and the main screen in Compose. The full sky art v3 is drawn
  (core SkyScene checked against the web's fixtures/sky-scenes; `sky` module paints it), animated
  unless the system's animations are off. No Compose screenshot tests yet.
- T093: Their day model, time-difference planner and screen, with ported Swift tests; the header
  darkens its top behind a high sun or moon, as on iOS.
- T094: onboarding, widget prompt, settings store and settings screen. No runtime permission is
  requested anywhere. Paywall gating for a third place came with T098.
- T095: Glance widget, small and medium, with a TextClock in the place's zone; WorkManager (2.7.1,
  the version Glance brings in) redraws it every 15 minutes from the cache and refetches files
  older than 3 hours. Each widget shows its own person (2026-12-14): a picker titled "Person" opens
  from "Widget settings" on Android 12+ (configuration_optional, reconfigurable) and when the widget
  is added on older versions; the choice lives in the widget's Glance state. A widget without a
  choice shows the first person; tapping a widget opens that person's Their day. Checked on the
  emulator with two widgets.
- Place files are fetched on foreground and after adding a place.
- Run on the Android Studio emulator (API 37) with live data: every screen, the widget on the home
  screen, Their day and sharing work; no crashes.
- T096, local part: moments in refreshed place files go through the moment policy (free tier, as
  there is no billing yet), notify with text built on the device, and otherwise stay a line under
  "Moments" in Their day. POST_NOTIFICATIONS is asked the first time a moment is ready; the
  background refresh only notifies once it is granted. Settings has a switch per moment type, the
  "notifications are off" line with a link to the system settings, and the warnings note. Not done:
  FCM topics (needs Firebase) and a run with a real moment (none were live; the Their day line and
  the card were checked with a test entry).
- T096, reminders (2026-12-14): important-day (REQ-DAY-005), awake (REQ-DAY-006, AwakePlanner ported
  with its Swift tests) and time-difference (REQ-DAY-007) reminders, planned together in core
  `LocalNotices` (nearest 60) and scheduled as inexact `setAndAllowWhileIdle` alarms, so no
  exact-alarm permission. Replanned after every change, refresh, reboot, update and clock or
  time-zone change. Settings has the important-day and time-difference switches and a call reminder
  per place. On the emulator, turning on a call reminder planned 7 alarms at 07:00 home time and
  brought up the permission question; turning it off cancelled them. Not checked: a reminder firing
  (the emulator clock was not changed).
- REQ-DAY-008 Send this sky (2026-12-14): button on Their day, card without a moment.
- T097: the sky card screen, the card image drawn on the device and the system share sheet (image
  plus line and link, no display name), opened from a notification or a line in Their day.
- T096, FCM (2026-12-14): firebase-messaging 26.0.3 and the google-services plugin 4.6.0 (applied
  only when android/app/google-services.json exists). Topics `city_<id>` follow the places; a
  data-only push refetches that city's file and runs the moment policy. The owner added the Android
  app to Firebase project askyaway-6ce8c; with google-services.json the emulator subscribed to its
  three city topics. Not checked: a push arriving (needs a real moment or the test-push trigger).
- Application id `app.askyaway.android` confirmed final by the owner (2026-12-14).
- T098 (2026-12-14): Play Billing 9.2.1 (billing-ktx), checked on the device only. Core
  `billing/Tier.kt` holds the rules (premium from owned purchases, 2 free places, the first two
  created stay live, trial days from the offer's free phase) with tests. The app's `billing/Store`
  loads yearly and monthly (subscriptions) and lifetime (one-time), buys with the trial offer for
  yearly when Play offers it, acknowledges new purchases, ignores suspended subscriptions and keeps
  the last tier so moments, the widget and start-up know it without Play. Paywall in Compose (parity
  with iOS, no Terms of Use link on Android yet); a third place and locked places open it; locked
  panels show "Unlock with Premium"; a locked person's widget shows the lock text; Settings has
  Restore purchases and, with a subscription, Manage subscription (Play's page). Checked on the
  emulator with three made-up people: the third is locked, tapping it or adding opens the paywall,
  Restore says it failed (no Play setup). Buying is not checked: it needs the Play Console app,
  the three products and a license tester.
- T098, on a phone (2026-12-17): from internal testing (version code 4) the paywall loaded the
  three products with Play's prices, and a test purchase of the yearly plan unlocked Premium. The
  paywall's small print now names Google Play (`pay.terms_play`, `pay.trial_note_play`). Not seen
  yet: the trial line, which needs an account that never had the yearly plan.
- T095, widget fixes (2026-12-17): the clock shrinks to fit (it was cut off on a 2-cell widget on a
  560 dpi phone), the temperature moves under the clock when the widget is tall, so the name and
  city get the full width, and every redraw stores a stamp in the widget's state, so a place file
  that arrives seconds after the first draw shows at once. Checked on the emulator.
- T099 (2026-12-17): capture on the emulator through mitmproxy; pass. Results, three findings and
  the Play data safety answers are in `docs/qa/network-capture-android.md`.

<tasks sprint="S14">
  <task id="T092" type="impl">
    <title>Call window, badge, main screen and sky panel</title>
    <depends></depends>
    <reqs>REQ-DAY-002, REQ-DAY-003, REQ-SKY-001, REQ-SKY-002, NFR-005</reqs>
    <files>/android/core/.../day/*.kt, /android/app/.../ui/main/*.kt</files>
    <acceptance>Ported T060 table tests pass; Compose screenshot tests for the 12 fixtures; TalkBack labels; font scale 2.0 without truncation.</acceptance>
  </task>
  <task id="T093" type="impl">
    <title>Their day screen</title>
    <depends>T092</depends>
    <reqs>REQ-DAY-001, REQ-DAY-004</reqs>
    <files>/android/app/.../ui/day/*.kt</files>
    <acceptance>Parity with T063.</acceptance>
  </task>
  <task id="T094" type="impl">
    <title>Onboarding, widget prompt and settings</title>
    <depends>T092</depends>
    <reqs>REQ-ONB-001, REQ-ONB-002, REQ-SET-001, REQ-PLC-001</reqs>
    <files>/android/app/.../ui/onboarding/*.kt, ui/settings/*.kt</files>
    <acceptance>Parity with T064–T065; no runtime permission requested during onboarding (Espresso/Compose test).</acceptance>
  </task>
  <task id="T095" type="impl">
    <title>Glance widgets and WorkManager refresh</title>
    <depends>T092</depends>
    <reqs>REQ-SKY-003, NFR-006</reqs>
    <files>/android/app/.../widget/*.kt</files>
    <acceptance>Small and medium widgets; sky updated from cached file every 15 min via scheduled updates without network; WorkManager refetch respects the 3h rule.</acceptance>
  </task>
  <task id="T096" type="impl">
    <title>Moments: FCM topics, policy, reminders, permission timing</title>
    <depends>T093</depends>
    <reqs>REQ-MOM-002, REQ-MOM-003, REQ-MOM-004, REQ-DAY-005, REQ-PAY-002</reqs>
    <files>/android/app/.../push/*.kt, /android/core/.../moments/*.kt</files>
    <acceptance>Ported T073 tests pass incl. severe-on-free; POST_NOTIFICATIONS requested only when first notification is ready (API 33+).</acceptance>
  </task>
  <task id="T097" type="impl">
    <title>Sky card and share intent</title>
    <depends>T096</depends>
    <reqs>REQ-MOM-005</reqs>
    <files>/android/app/.../ui/skycard/*.kt</files>
    <acceptance>Parity with T078.</acceptance>
  </task>
  <task id="T098" type="impl">
    <title>Play Billing paywall and tier gating</title>
    <depends>T094</depends>
    <reqs>REQ-PAY-001, REQ-PLC-003</reqs>
    <files>/android/app/.../billing/*.kt</files>
    <acceptance>Parity with T079–T080 using Play Billing test cards/license testers; local purchase token check only.</acceptance>
  </task>
  <task id="T099" type="manual">
    <title>Android network capture and data safety form</title>
    <depends>T095, T096, T097, T098</depends>
    <files>/docs/qa/network-capture-android.md</files>
    <acceptance>Same result as T082; Play data safety answers reflect FCM instance ID handling.</acceptance>
  </task>
</tasks>
