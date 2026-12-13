---
spec: askyaway
spec_version: 0.2.7
status: draft
updated: 2026-12-14
owner: product owner (solo founder)
product_name: A Sky Away       # chosen 2026-12-11; askyaway.app and askyaway.com registered; trademark check still open (OQ-01)
tagline: "Their sky, close by."   # proposal after the rename, owner to confirm
scope:
  customers: [EU, EEA, UK, CH]
  data_coverage: worldwide      # watched cities may be anywhere
  launch_market: nl             # Netherlands + Flanders
  launch_locales: [nl, en]
  next_locales: [de, tr, pl, ar, es]   # assumption: largest diaspora groups in NL/Flanders; owner to confirm (REQ-LOC-001)
constraints: [cheap, private, solo-founder]
platforms:
  order: [pipeline, web, ios, android]
  ios_min: "17.0"
  android_min_sdk: 26
currency: EUR
---

# A Sky Away: build specification

## 0. How to read this file

- This file is the single source of truth for building A Sky Away v1 (MVP). Where it conflicts with other documents, this file wins.
- Requirement IDs are stable. Code, tests and commits reference them (`REQ-SKY-003`). Never renumber; deprecate instead.
- Keywords **MUST**, **MUST NOT**, **SHOULD**, **MAY** follow RFC 2119.
- Blocks fenced as `yaml` or `json` are normative and machine-parsed. Prose explains them.
- Each requirement has `acceptance` criteria. A requirement is done when all of them pass as automated tests unless marked `manual`.
- `assumption: true` marks a value that is a guess to be validated, not a fact.
- Items under §13 (Open questions) block nothing in the MVP unless marked `blocking: true`.

## 1. Product summary

A Sky Away is a live window to the places where the people you miss are: their sky, their local time and what kind of day it is there.

The user adds a person (a name, stored only on the device) and a city. The app shows that city's sky as it is now, drawn from the sun's real position and the current weather, with local time and temperature. It tells the user when both are awake, what holidays are coming there, and sends a few notifications a month when something notable happens there.

The user picks a city, not a person. No one is tracked.

```yaml
mvp_features:
  - id: F1
    name: Live sky
    summary: Home screen and widget showing each place's current sky, local time and temperature.
  - id: F2
    name: Their day
    summary: The next 24 hours at a place, the shared waking window, and upcoming holidays and important days there.
  - id: F3
    name: Moments
    summary: Rare notifications when something notable happens at a place, each opening a shareable sky card.
```

## 2. Non-goals (MUST NOT build in v1)

```yaml
non_goals:
  - NG-01: Location sharing or any tracking of people.
  - NG-02: Chat, feeds, profiles, followers or any social graph. Messages go through the user's own messenger.
  - NG-03: User accounts, sign-in, email collection or contact upload.
  - NG-04: A general weather app for the user's own location (no radar, no 10-day tables).
  - NG-05: An AI assistant or any per-user AI inference.
  - NG-06: Advertising or advertising SDKs.
  - NG-07: Third-party analytics, crash or attribution SDKs that send identifiers.
  - NG-08: A news feed. ("Talk of the town" is post-MVP; see §12.)
```

## 3. Glossary

```yaml
glossary:
  place: A user-created pairing of a display name and a city, stored only on the device.
  city: A GeoNames feature with id, name, country, admin region, lat, lon and IANA time zone.
  city_id: GeoNames integer id, as a string. The only identifier the server ever sees.
  place_file: The server-built JSON document for one city (§7.1).
  moment: A notable event at a city that may trigger a notification (§6.3).
  sky_card: An image plus short text the user can send through any messenger (REQ-MOM-005).
  home: The user's own city, chosen in settings or derived from the device time zone. Stored on device.
  waking_window: Hours a person is assumed awake. Default 07:00–23:00 local, editable per place and for home.
  call_window: Intersection of the home waking window and a place's waking window, expressed in home time.
```

## 4. Architecture

```yaml
architecture:
  principle: All logic that depends on public data runs once per city on the server. Clients only fetch, compute sun position, and draw.
  components:
    pipeline:
      runtime: Cloudflare Workers (TypeScript) with Cron Triggers
      storage: Cloudflare R2 (place files), Cloudflare KV (city registry)
      cdn: Cloudflare cache in front of R2
    push:
      service: Firebase Cloud Messaging topics, one topic per city (topic = "city_<city_id>")
      note: Clients subscribe to topics on the device. The server never receives or stores push tokens.
    web:
      stack: Static TypeScript site (Astro or plain Vite), deployed on Cloudflare Pages
      role: Landing page, one page per shared sky card, desktop view of a place
    ios:
      stack: Swift 5.10+, SwiftUI, WidgetKit, App Intents
    android:
      stack: Kotlin, Jetpack Compose, Glance app widgets, WorkManager
  shared_code:
    - sky_model: Pure function spec (§8) implemented in TypeScript, Swift and Kotlin, verified against one shared fixture file.
    - schemas: /schemas/*.json is the canonical JSON Schema; client models are generated or hand-checked against it.
```

```yaml
repo_layout:
  /spec.md: this file
  /schemas/place-file.v1.schema.json: §7.1
  /schemas/important-days.v1.schema.json: §7.3
  /fixtures/sky/*.json: sky model test vectors (§8.4)
  /fixtures/place-files/*.json: sample place files for client tests
  /data/important-days.v1.json: compiled rule table (§7.3)
  /pipeline: Cloudflare Worker (TypeScript)
  /web: static site
  /ios: Xcode project (app + widget extension)
  /android: Gradle project (app + Glance widget)
  /docs: privacy policy, store texts per locale
```

## 5. Data sources

```yaml
data_sources:
  - id: DS-TZ
    what: Time zones
    source: IANA tz database (via platform APIs on device; via Intl / luxon in pipeline)
    licence: public domain
  - id: DS-SUN
    what: Sun and moon position, sunrise, sunset, twilight
    source: Computed (NOAA solar position algorithm or equivalent)
    licence: none needed
  - id: DS-CITY
    what: City search and metadata
    source: GeoNames cities1000 dump, preprocessed into a static search index
    licence: CC BY 4.0, attribution required
  - id: DS-WX1
    what: Hourly forecast (temperature, weather code, cloud cover, precipitation, snowfall, wind)
    source: Open-Meteo forecast API, commercial plan
    licence: CC BY 4.0 data; free API is non-commercial only
    status: API Standard, €29/month for 1M calls (open-meteo.com/en/pricing, checked 2026-12-11)
  - id: DS-WX2
    what: Fallback forecast
    source: MET Norway Locationforecast 2.0
    licence: CC BY 4.0; identify via User-Agent; calls only from pipeline, never from apps
  - id: DS-HOL
    what: Public holidays per country and subdivision
    source: Nager.Date (public API or self-hosted)
    licence: MIT
  - id: DS-IMP
    what: Important days not in holiday data (Mother's Day, Father's Day, etc.)
    source: /data/important-days.v1.json, compiled by us from public references
    licence: own work
  - id: DS-EQ
    what: Earthquakes
    source: USGS GeoJSON feeds (all_hour, significant_week)
    licence: US public domain
  - id: DS-HAZ
    what: Cyclones, floods, volcanoes
    source: GDACS RSS/GeoJSON
    licence: to confirm (OQ-04); automated, unreviewed data
    status: optional for MVP; ship behind flag `hazards_gdacs`
attribution:
  MUST: Show "Weather data by Open-Meteo (CC BY 4.0)", "MET Norway", "GeoNames" and "Nager.Date" in Settings > About.
```

## 6. Functional requirements

### 6.1 F1 Live sky

```yaml
- id: REQ-PLC-001
  title: Add a place without an account
  must: The user adds a place by entering a display name and choosing a city from search. No account, sign-in or permission prompt is shown.
  acceptance:
    - From a fresh install, a place can be added and its sky shown within 30 seconds (manual, timed).
    - No network request contains the display name (proxy capture test).
    - No OS permission dialog appears during the flow.

- id: REQ-PLC-002
  title: City search runs on device
  must: City search queries a bundled or downloaded static index. Keystrokes MUST NOT be sent to any server.
  acceptance:
    - With network disabled, typing "Vanc" returns Vancouver (Canada) and Vancouver (Washington, US) as the top two results.
    - Each result shows city, admin region or country, and the current local time there.

- id: REQ-PLC-003
  title: Place limits by tier
  must: Free tier allows 2 places. Premium allows unlimited places.
  acceptance:
    - Adding a third place on free tier shows the paywall and does not create the place.
    - Downgrading keeps all places stored but shows only the two first-created places as live; others show a lock state.

- id: REQ-PLC-004
  title: Local storage only
  must: Places (name, optional photo, city_id, waking window, order) are stored only on the device and in the OS's own encrypted backup.
  acceptance:
    - Server code has no endpoint that accepts place data (code review + route list test).

- id: REQ-PLC-005
  title: Manage places
  must: The user can rename, reorder and delete a place. Delete is offered as a swipe action in the place list and as a button in that place's settings, and always asks for confirmation. Changing a place's city is delete and re-add (no separate edit in v1).
  acceptance:
    - Deleting a place removes it from the device store, every widget and Control that showed it (they fall back to the first remaining place, or the empty state), its pending notifications and its moment history.
    - On free tier with places in the lock state (REQ-PLC-003), deleting the live place makes the oldest remaining place live.
    - Deleting the only place returns the app to the onboarding screen.
    - Renaming changes the name everywhere it is shown (sky panel, widgets, notifications scheduled after the change) without a network request.
    - Reordering changes the order in the place list, the widget place picker and the Control place picker.
    - The confirmation can be cancelled; cancelling changes nothing.

- id: REQ-PLC-006
  title: Place photo
  must: The user can add, replace and remove an optional photo per place in that place's settings, using the system photo picker (no photo-library permission). The photo is shown as a small round "window" with a white ring in the bottom trailing corner of the sky, on the hill.
  acceptance:
    - The photo appears in the sky panel, the Their day header, the small and medium home-screen widgets and StandBy; not in lock-screen (accessory) widgets.
    - The photo is stored downscaled on the device only (REQ-PLC-004) and is never part of a network request or the sky card (proxy capture test).
    - Without a photo the sky looks exactly as before (snapshot tests unchanged).
    - "Remove photo" (with confirmation) deletes the stored image from the device and returns the panel, Their day and every widget to the no-photo look; deleting a place (REQ-PLC-005) deletes its photo too.
    - The time, temperature and status stay legible with a photo, including at accessibility text sizes and right-to-left.

- id: REQ-SKY-001
  title: Sky panel
  must: Each place renders a sky panel showing local time (HH:mm, tabular numerals), temperature (°C default, °F setting), and a sky drawn by the sky model (§8).
  acceptance:
    - Snapshot tests for the 12 fixtures in /fixtures/sky match within tolerance.

- id: REQ-SKY-002
  title: Main screen
  must: The main screen is a vertical list of sky panels, one per place, each with name, city, one status line, and a call badge (REQ-DAY-003). Tapping opens Their day.
  acceptance:
    - Status line text comes from place_file.now.summary_key, localised on device.

- id: REQ-SKY-003
  title: Widgets
  must: Provide home-screen widgets (small, medium) and lock-screen widgets (iOS accessoryRectangular and accessoryCircular). Each widget shows one place.
  should: Precompute a 24-hour timeline at 15-minute steps from the cached place file so the sky changes without a network refresh.
  acceptance:
    - iOS widget requests at most 1 timeline reload per hour (WidgetKit budget is roughly 40–70 per day).
    - With network disabled for 12 hours, the widget still shows correct local time and a sky consistent with sun position.

- id: REQ-SKY-004
  title: Freshness
  must: Clients fetch a place file when the cached copy is older than 3 hours, on app foreground, and on push receipt for that city.
  acceptance:
    - A place file with generated_at older than 12 hours shows a subtle "updated Xh ago" label.

- id: REQ-SKY-005
  title: StandBy
  must: The small and medium home-screen widgets render well in StandBy (iPhone on its side while charging), with the sky full-bleed and readable text, including StandBy night mode.
  acceptance:
    - Snapshot tests of both families in the StandBy and night-mode rendering contexts.
    - Manual: checked on a device in StandBy.
```

### 6.2 F2 Their day

```yaml
- id: REQ-DAY-001
  title: Next 24 hours
  must: Their day shows a daylight band for the next 24 hours in the place's local time, with sunrise and sunset labelled, and four forecast tiles at 6-hour steps.
  acceptance:
    - Sunrise and sunset match the sun model within 2 minutes for the fixtures.

- id: REQ-DAY-002
  title: Call window
  must: Compute call_window as the intersection of the home waking window and the place's waking window over the next 24 hours, displayed in home time.
  acceptance:
    - Home Amsterdam 07:00–23:00, place Cebu 07:00–23:00, reference 2026-11-29T16:40+01:00 → window 07:00–16:00 home time on 2026-11-30.
    - No overlap → show "No shared waking hours today" and the next overlap.
    - DST transitions on either side are handled (tests for last Sunday of March and October in Europe).

- id: REQ-DAY-003
  title: Call badge
  must: The main screen shows per place one of: "Good time to call" (now inside call_window), "Early there" (place local time before waking window start), "Late there" (after waking window end), or nothing.
  acceptance:
    - Badge logic covered by table-driven unit tests.

- id: REQ-DAY-004
  title: Coming up there
  must: Show the next 3 holidays or important days at the place within 60 days, from place_file.days.
  acceptance:
    - Subdivision holidays are included only when the city's admin region matches.

- id: REQ-DAY-005
  title: Important-day reminders
  must: Notify the user 3 days before and on the morning of an important day at a place (e.g. Mother's Day in that country), at 09:00 home time.
  acceptance:
    - Scheduled as local notifications on device from place_file.days; no server involvement.
    - Available on free tier.

- id: REQ-DAY-006
  title: Awake reminder
  must: Per place, the user MAY turn on one local notification when the call window (REQ-DAY-002) opens ("Mama is awake now. Good time to call."). At most one per place per day, never inside the user's own sleeping hours. Off by default.
  acceptance:
    - Scheduled on device from the home and place waking windows; no server involvement.
    - Rescheduled when a waking window, the home city or the place changes.
    - DST transitions on either side are handled (same test dates as REQ-DAY-002).
    - Available on free tier.  # assumption: true, revisit with OQ-08

- id: REQ-DAY-007
  title: Time-difference change notice
  must: When a daylight-saving change on either side alters the offset between home and a place, Their day shows it from 7 days before, and one local notification is sent 2 days before at 09:00 home time ("From Sunday, Lena is 1 hour ahead instead of 2.").
  acceptance:
    - Computed on device from the OS time-zone database; no server involvement.
    - Tests: Amsterdam vs Cebu (no DST at the place), Amsterdam vs New York (different change dates in March and November), Amsterdam vs Sydney (opposite hemispheres).
    - Not counted against the moment quota (REQ-MOM-003). Available on free tier.

- id: REQ-DAY-008
  title: Send this sky
  must: Their day has a "Send this sky" button that opens the sky card (REQ-MOM-005) for the place without a moment. The card shows the place's current sky, city, local time, temperature and current weather summary as its title. There is no eyebrow and no warning note.
  acceptance:
    - The share payload is the same as for a moment card - the user's line and https://<domain>/s/<city_id> - and contains no display name unless the user typed it.
    - Works offline from the cached place file. Shows the same stale state as Their day when the file is old.
    - Not counted against the moment quota (REQ-MOM-003). Available on free tier.
```

### 6.3 F3 Moments

```yaml
- id: REQ-MOM-001
  title: Moment detection runs in the pipeline
  must: The pipeline evaluates moment rules (§6.3.1) for every active city on each refresh and records new moments in place_file.moments and the city's event log.
  acceptance:
    - Each rule has fixture-based unit tests for trigger and non-trigger cases.

- id: REQ-MOM-002
  title: Push delivery by topic
  must: A new moment sends one FCM message to topic city_<city_id>. The payload contains only city_id, moment id, type and severity. No text is generated per user.
  acceptance:
    - The client builds the notification text locally, using the place's display name ("It is snowing where Lena is").

- id: REQ-MOM-003
  title: Rate limits
  must: Clients show at most 1 non-severe moment per place per 72 hours. Free tier shows at most 1 non-severe moment per calendar month across all places. Severe moments (severity=severe) are always shown on all tiers.
  acceptance:
    - Suppressed moments still appear in Their day as a line, without a notification.

- id: REQ-MOM-004
  title: Notification permission timing
  must: Request notification permission only when the first moment or important-day reminder is ready to deliver, never during onboarding.

- id: REQ-MOM-005
  title: Sky card
  must: A moment, or Send this sky (REQ-DAY-008), opens a sky card screen with the sky image, a headline, an editable one-line message, and "Send with your messenger" (OS share sheet). The image is rendered on device. The shared link is https://<domain>/s/<city_id> and contains nothing else.
  acceptance:
    - The share payload contains no display name unless the user typed it in the message.
    - /s/<city_id> on the web renders the current sky of that city and an install link.

- id: REQ-MOM-006
  title: Warnings are informative only
  must: The app states that storm, heat, cold, earthquake and weather-warning information is for information only and does not replace official warnings or local authorities. The note is shown in About, under the notification toggles in Settings, and on the sky card of a severe moment (storm, earthquake, hazard_alert). It is not added to the notification text itself.
  acceptance:
    - The note appears in all three places in every launch locale, including at accessibility text sizes and right-to-left.
    - The web page /s/<city_id> shows the same note when it shows a severe moment.
```

#### 6.3.1 Moment rules

```yaml
moment_rules:
  - type: first_snow
    severity: normal
    trigger: snowfall_cm > 0 in the last 3 hours AND no snowfall recorded in the previous 120 days for this city
    note: Requires 120-day event log per city; until the log is 120 days old, use Open-Meteo historical data for the check.
  - type: heat_wave
    severity: normal
    trigger: forecast daily max >= 35 °C on 3 consecutive days starting within 48 hours
    assumption: true   # fixed threshold; per-climate percentiles post-MVP
  - type: cold_snap
    severity: normal
    trigger: forecast daily min <= -10 °C on 2 consecutive days starting within 48 hours
    assumption: true
  - type: storm
    severity: normal
    trigger: forecast wind gusts >= 90 km/h within 24 hours
    assumption: true
  - type: earthquake
    severity: severe
    trigger: USGS event with magnitude >= 5.0 within 150 km, or >= 4.0 within 50 km, in the last hour
  - type: hazard_alert
    severity: severe
    trigger: GDACS orange or red alert whose area contains the city
    flag: hazards_gdacs
  - type: holiday_tomorrow
    severity: normal
    trigger: public holiday at the city tomorrow (local date)
dedupe: Same type for the same city within 7 days is one moment (except earthquake).
```

### 6.4 Onboarding and settings

```yaml
- id: REQ-ONB-001
  title: First run
  must: First screen asks "Who do you miss?" with name and city fields, a live preview of the chosen city's sky, and one button "Show their sky". Home city is derived from the device time zone and editable later.
  acceptance:
    - Copy in nl and en per /docs/strings.

- id: REQ-ONB-002
  title: Widget prompt
  must: After the first place is added, show one screen explaining how to add the widget, with a "Later" option.

- id: REQ-SET-001
  title: Settings
  must: Settings contains home city, temperature unit, default waking window, the place list (rename, reorder, delete, photo; REQ-PLC-005, REQ-PLC-006), per-place waking window, per-place awake reminder (REQ-DAY-006), notification toggles per moment type, restore purchases, manage subscription, send feedback, about and attribution, privacy policy.
  acceptance:
    - Restore purchases in Settings runs the same restore as the paywall and reports the result.
    - Manage subscription opens the system subscription sheet; it is shown only while a subscription is active.
    - When notification permission is denied, the notification section says so and offers a button to the app's page in the system Settings; the moment toggles are shown as not delivering.
    - Send feedback opens a mail draft to the support address with the app version and iOS version; no other data is attached.
```

### 6.5 Monetisation

```yaml
pricing:
  currency: EUR
  # Prices for band A, VAT included. Low on purpose: wide adoption over margin. Under OurSky and
  # Sky for Two (~$40/year) and Widgetable (~$20/year); see docs/project/pricing.md for the reasoning.
  products:
    - id: askyaway.premium.monthly
      price: 1.49
      period: P1M
    - id: askyaway.premium.yearly
      price: 9.99
      period: P1Y
      display: shown first, as default
      introductory_offer: 14-day free trial, yearly only (Apple allows one introductory offer per person per subscription group)
      trial_terms: >-
        With yearly selected and the trial still available, the paywall shows pay.trial ("Free for 14 days, then
        €9.99 a year.") and pay.trial_note ("Cancel before the trial ends and you won't be charged. Renews yearly
        until you cancel in Settings."). A local notification (trial.ends_soon) fires 2 days before a trial that
        will renew ends, and is removed when the person cancels. It never says "cancel any time", which reads
        as a refund promise. Copy owner-approved 2026-12-11; the trial is on in the StoreKit file and still has
        to be created in App Store Connect.
    - id: askyaway.premium.lifetime
      price: 24.99
      type: non-consumable
      launch_price: 19.99 for the first 2 months after launch ("founders price", said as such)
  regional_bands:
    # Set by hand per storefront in App Store Connect and Play Console; the stores' automatic
    # conversions only follow exchange rates. Never below the store's minimum price.
    A: { share: 1.0,  examples: [EU, EEA, UK, CH, US, CA, AU, JP, Gulf states] }
    B: { share: 0.6,  examples: [PL, TR, BR, MX, ZA, MY, TH] }
    C: { share: 0.35, examples: [PH, IN, ID, VN, PK, BD, NG, EG, SR] }
    note: Bands B and C apply once the app is sold outside the customer scope (OQ-09).
  costs:
    # Running costs at launch scale, per year: Apple Developer €99, domains ~€35, Open-Meteo
    # Standard €348, Cloudflare Workers ~€60. About €550 a year; NFR-003 caps growth costs.
    break_even: about 115 paying users at a 50/25/25 mix over bands A/B/C, after VAT and a 15 % store fee
  store_programmes: Apple App Store Small Business Program and Google Play's 15 % rate (owner enrols)
  assumption: true
  billing: StoreKit 2 (iOS), Google Play Billing (Android). No own payment processing.
  receipt_validation: on device (StoreKit 2 Transaction verification; Play Billing purchase token checked locally). No server.

tiers:
  free:
    places: 2
    widgets: [home_small, home_medium]
    their_day: true
    important_day_reminders: true
    awake_reminders: true          # REQ-DAY-006, assumption: true
    offset_change_notices: true    # REQ-DAY-007
    severe_moments: true
    normal_moments_per_month: 1
    sky_cards: unlimited             # sending is how people find the app; never gated
  premium:
    places: unlimited
    widgets: [home_small, home_medium, lock_rect, lock_circular]
    their_day: true
    important_day_reminders: true
    awake_reminders: true
    offset_change_notices: true
    severe_moments: true
    normal_moments_per_month: unlimited   # still subject to 72h per-place limit
    sky_cards: unlimited
    later: [time scrub, own photo on a sky card, alternate app icons]   # candidates, each needs its own requirement

- id: REQ-PAY-001
  title: Paywall
  must: The paywall shows yearly first, then monthly and lifetime, the renewal terms, restore purchases, and links to the Terms of Use (EULA) and the privacy policy (App Store Review Guideline 3.1.2). It appears only when the user tries a premium action.
- id: REQ-PAY-002
  title: Severe alerts never paywalled
  must: No code path gates severe moments on tier.
  acceptance:
    - Unit test asserts severe moments deliver on free tier with the monthly quota exhausted.

- id: REQ-PAY-003
  title: Family Sharing
  must: Family Sharing is enabled for all three products (monthly, yearly, lifetime). A family-shared entitlement unlocks premium exactly like a purchase.
  acceptance:
    - StoreKit configuration test with a family-shared transaction grants premium; revoking it returns to free with the REQ-PLC-003 lock state.
    - Manual: Family Sharing switched on per product in App Store Connect. Note that Apple does not allow switching it off again for a product.
```

### 6.6 System integration

```yaml
- id: REQ-SYS-001
  title: Siri, Shortcuts and Spotlight
  must: Provide App Intents for "What time is it at <place>?" (local time, temperature and status line), "Is it a good time to call <place>?" (from the call badge, REQ-DAY-003) and "Show <place>'s sky" (opens the place). The place parameter uses the display names stored on device.
  acceptance:
    - Answers are computed on device from the cache and work offline; no display name leaves the device.
    - Unit tests for each intent's result, including a place with no cached place file.
    - Manual: spoken checks with Siri in nl and en.

- id: REQ-SYS-002
  title: Control
  must: On iOS 18 and later, a Control Center and Lock Screen control opens a chosen place's sky. On iOS 17 the app works without it.
  acceptance:
    - The control's place picker lists the stored places; a deleted place falls back to the first place.

- id: REQ-LOC-001
  title: More languages
  must: At M5, app, widgets, notifications, Siri answers, store listing and the /s/<city_id> web page ship in launch_locales plus next_locales. Each locale is drafted, then reviewed by a native speaker before it ships.
  acceptance:
    - Every key in /docs/strings/en.json exists in each shipped locale (automated check).
    - RTL snapshot tests for ar (main screen, Their day, widgets).
    - Manual: native-speaker sign-off per locale in /docs/qa-checklist.md.
```

## 7. Data contracts

### 7.1 Place file

Path: `GET https://data.<domain>/v1/places/<city_id>.json`

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "$id": "place-file.v1",
  "type": "object",
  "required": ["v", "city", "generated_at", "now", "hourly", "sun", "days", "moments"],
  "properties": {
    "v": { "const": 1 },
    "city": {
      "type": "object",
      "required": ["id", "name", "country", "lat", "lon", "tz"],
      "properties": {
        "id": { "type": "string", "pattern": "^[0-9]+$" },
        "name": { "type": "string" },
        "country": { "type": "string", "pattern": "^[A-Z]{2}$" },
        "admin1": { "type": "string" },
        "lat": { "type": "number" },
        "lon": { "type": "number" },
        "tz": { "type": "string" }
      }
    },
    "generated_at": { "type": "string", "format": "date-time" },
    "source": { "enum": ["open-meteo", "met-norway"] },
    "now": {
      "type": "object",
      "required": ["temp_c", "wmo_code", "cloud_cover", "is_day", "summary_key"],
      "properties": {
        "temp_c": { "type": "number" },
        "wmo_code": { "type": "integer" },
        "cloud_cover": { "type": "integer", "minimum": 0, "maximum": 100 },
        "precip_mm": { "type": "number" },
        "snowfall_cm": { "type": "number" },
        "wind_gust_kmh": { "type": "number" },
        "is_day": { "type": "boolean" },
        "summary_key": { "type": "string", "description": "Localisation key, e.g. wx.rain.light.night" }
      }
    },
    "hourly": {
      "type": "array",
      "minItems": 48,
      "items": {
        "type": "object",
        "required": ["t", "temp_c", "wmo_code", "cloud_cover", "precip_mm"],
        "properties": {
          "t": { "type": "string", "format": "date-time" },
          "temp_c": { "type": "number" },
          "wmo_code": { "type": "integer" },
          "cloud_cover": { "type": "integer" },
          "precip_mm": { "type": "number" },
          "snowfall_cm": { "type": "number" }
        }
      }
    },
    "sun": {
      "type": "array",
      "description": "Next 3 local days",
      "items": {
        "type": "object",
        "required": ["date", "sunrise", "sunset"],
        "properties": {
          "date": { "type": "string", "format": "date" },
          "sunrise": { "type": ["string", "null"], "format": "date-time" },
          "sunset": { "type": ["string", "null"], "format": "date-time" },
          "polar": { "enum": ["day", "night", null] }
        }
      }
    },
    "days": {
      "type": "array",
      "description": "Holidays and important days in the next 60 days",
      "items": {
        "type": "object",
        "required": ["date", "kind", "name_key"],
        "properties": {
          "date": { "type": "string", "format": "date" },
          "kind": { "enum": ["public_holiday", "important_day"] },
          "name_key": { "type": "string" },
          "name_local": { "type": "string" },
          "name_en": { "type": "string" }
        }
      }
    },
    "moments": {
      "type": "array",
      "description": "Moments in the last 7 days, newest first",
      "items": {
        "type": "object",
        "required": ["id", "type", "severity", "at"],
        "properties": {
          "id": { "type": "string" },
          "type": { "enum": ["first_snow", "heat_wave", "cold_snap", "storm", "earthquake", "hazard_alert", "holiday_tomorrow"] },
          "severity": { "enum": ["normal", "severe"] },
          "at": { "type": "string", "format": "date-time" },
          "data": { "type": "object" }
        }
      }
    },
    "attribution": { "type": "array", "items": { "type": "string" } }
  }
}
```

Constraints:

```yaml
place_file:
  max_size_bytes: 24000
  content_type: application/json
  cache_control: "public, max-age=900, stale-while-revalidate=10800"
  cors: "Access-Control-Allow-Origin: *"
  MUST_NOT_contain: [any user identifier, push tokens, request metadata]
```

### 7.2 Pipeline endpoints

```yaml
endpoints:
  - method: GET
    path: /v1/places/{city_id}.json
    behaviour:
      - If R2 object exists and generated_at < 3h ago, return it.
      - Else return the stale object if present (stale-while-revalidate) and enqueue a rebuild; if absent, build synchronously (timeout 8s) and return.
      - Record last_requested_at for city_id in KV (date resolution only, no counters per client).
    errors:
      404: city_id not in GeoNames index
      503: build failed and no stale object exists
  - method: GET
    path: /v1/health
    behaviour: Returns build version and counts of active cities. No auth.
cron:
  - schedule: "0 */3 * * *"
    job: refresh_active_cities
    definition: Rebuild place files for cities with last_requested_at within 7 days. Evaluate moment rules. Send FCM topic messages for new moments.
  - schedule: "*/10 * * * *"
    job: earthquake_watch
    definition: Fetch USGS all_hour feed; for each event, find active cities within radius; emit earthquake moments.
  - schedule: "0 3 * * *"
    job: prune
    definition: Delete place files and registry entries for cities not requested in 30 days. Trim event logs to 130 days.
rate_limits:
  per_ip: 120 requests/minute on /v1/places (Cloudflare rule), no IP logging beyond Cloudflare defaults
```

### 7.3 Important-days table

```json
{
  "$id": "important-days.v1",
  "type": "object",
  "required": ["v", "rules"],
  "properties": {
    "v": { "const": 1 },
    "rules": {
      "type": "array",
      "items": {
        "type": "object",
        "required": ["key", "countries", "rule"],
        "properties": {
          "key": { "type": "string", "examples": ["mothers_day", "fathers_day"] },
          "countries": { "type": "array", "items": { "type": "string", "pattern": "^[A-Z]{2}$" } },
          "rule": {
            "description": "One of: fixed MM-DD; nth weekday of month; offset from Easter (western or orthodox); last weekday of month",
            "oneOf": [
              { "type": "object", "required": ["fixed"], "properties": { "fixed": { "type": "string", "pattern": "^[0-1][0-9]-[0-3][0-9]$" } } },
              { "type": "object", "required": ["month", "weekday", "nth"], "properties": { "month": { "type": "integer" }, "weekday": { "type": "integer", "minimum": 1, "maximum": 7 }, "nth": { "type": "integer", "minimum": -1, "maximum": 5 } } },
              { "type": "object", "required": ["easter", "offset_days"], "properties": { "easter": { "enum": ["western", "orthodox"] }, "offset_days": { "type": "integer" } } }
            ]
          },
          "source_url": { "type": "string", "format": "uri" }
        }
      }
    }
  }
}
```

Seed examples (MUST be verified against `source_url` before release):

```yaml
seed_rules:
  - { key: mothers_day, countries: [US, NL, BE, DE, CA, AU], rule: { month: 5, weekday: 7, nth: 2 } }
  - { key: mothers_day, countries: [MX], rule: { fixed: "05-10" } }
  - { key: mothers_day, countries: [PL], rule: { fixed: "05-26" } }
  - { key: mothers_day, countries: [EG, JO, LB], rule: { fixed: "03-21" } }
  - { key: mothers_day, countries: [GB, IE], rule: { easter: western, offset_days: -21 } }
  - { key: mothers_day, countries: [FR], rule: { month: 5, weekday: 7, nth: -1 }, note: "moves to first Sunday of June when it coincides with Pentecost" }
```

## 8. Sky model

### 8.1 Inputs and outputs

```yaml
sky_model:
  inputs:
    sun_altitude_deg: computed on device from lat, lon, time
    cloud_cover: 0-100 from place_file.hourly (nearest hour)
    precip_mm: from place_file.hourly
    snowfall_cm: from place_file.hourly
    wmo_code: from place_file.hourly
    wind_gust_kmh: from place_file.now (hourly carries no gusts in v1); missing means calm
    temp_c: from place_file.hourly (nearest hour), else now; missing means no heat sky
    moon_phase: computed on device
  output:
    gradient: 3 colour stops (top, middle, bottom) as sRGB hex
    overlays: subset of [sun, moon, stars, clouds_light, clouds_heavy, rain, snow, fog, wind, storm]
    horizon: colour for the ground
    weather: one sky art v3 weather type (clear, partly, cloudy, overcast, fog, drizzle, rain, downpour,
      thunder, snow, blizzard, sleet, freezing, hail, windy, rainwind, storm, heat)
    light: night, twilight, golden or day (nearest palette anchor)
    cloud, cloud_grey, fog: colours for the clouds, staircase back pills and fog bands
  determinism: Same inputs MUST produce identical output on all three platforms.
```

### 8.2 Base palette by sun altitude

Sky art v3 (`docs/design/sky-v3/`, owner approval 2026-12-11). Four palettes, interpolated linearly
in OKLab between anchors; flat below -10 and above 20 degrees. Ground, cloud, grey, fog and snow-ground
colours per light are in `docs/sky-model.md` decision 10.

```yaml
palettes:
  - { anchor: -10, name: night,    stops: ["#0C1127", "#151D3C", "#222B4E"], ground: "#070A18" }
  - { anchor: 0,   name: twilight, stops: ["#5B6A90", "#9D8698", "#BE9B9C"], ground: "#3E4A63" }
  - { anchor: 8,   name: golden,   stops: ["#3F5E9C", "#C48A84", "#F3C493"], ground: "#4B3A44" }
  - { anchor: 20,  name: day,      stops: ["#2069BC", "#4A96DD", "#8BC1EC"], ground: "#2C6A4C" }
```

### 8.3 Weather modifiers

```yaml
modifiers:
  # Overlays. The weather type and its colours follow from them (docs/sky-model.md decision 10).
  - when: cloud_cover >= 70
    do: add clouds_heavy
  - when: 30 <= cloud_cover < 70
    do: add clouds_light
  - when: precip_mm >= 0.2 and snowfall_cm == 0
    do: add rain
  - when: snowfall_cm > 0
    do: add snow
  - when: wmo_code in [45, 48]
    do: add fog
  - when: 50 <= wind_gust_kmh < 90
    do: add wind (clouds move faster, wind clouds are long and thin, rain slants further)
  - when: wind_gust_kmh >= 90
    do: add storm (clouds_heavy, no sun or moon; the storm weather type draws dark racing clouds and rain blown almost sideways)
    note: >-
      The same threshold as the storm moment (§6.3.1), so the sky and the notification always
      agree. With wmo_code 95–99 the thunderstorm sky wins and only its rain slants. The wind threshold of
      50 km/h is an owner decision (2026-12-11).
  - when: sun_altitude_deg < -6 and cloud_cover < 40
    do: add stars
  - when: sun_altitude_deg > 0 and cloud_cover < 70
    do: add sun at azimuth-mapped x position
  - when: sun_altitude_deg <= 0 and moon above horizon and cloud_cover < 70
    do: add moon with phase
    note: Heavy cloud (the clouds_heavy threshold) hides the sun and moon (owner decision 2026-12-06).
```

### 8.4 Test vectors

`/fixtures/sky/*.json` MUST contain at least these 12 cases, each with inputs and expected output. All three implementations run the same file in CI.

```yaml
fixtures_required:
  - cebu_night_rain        # 2026-11-29T15:40Z, Cebu
  - krakow_dusk_snow       # 2026-11-29T15:40Z, Kraków
  - paramaribo_noon_clear
  - vancouver_sunrise_fog
  - tromso_polar_night
  - tromso_midnight_sun
  - amsterdam_overcast_day
  - dubai_golden_hour
  - sydney_clear_night_full_moon
  - reykjavik_civil_twilight
  - lagos_heavy_rain_day
  - quito_equator_noon
```

## 9. Privacy and security

```yaml
privacy:
  server_receives:
    - city_id in a GET request path
    - IP address and User-Agent in transit (Cloudflare); not stored by our code
  server_never_receives: [display names, photos, place lists, home city, waking windows, push tokens, purchase receipts, device identifiers]
  push: Topic subscription happens on device via FCM SDK. Note that FCM itself is a Google service (see OQ-05).
  analytics: Only aggregate counts derived from CDN request logs (requests per day, active cities). No SDK.
  crash_reporting: OS-provided only (App Store Connect / Play Console). No third-party SDK.
  store_labels:
    ios: aim for "Data Not Collected"; verify with FCM SDK data disclosure before submission
    android: data safety form reflects FCM instance ID handling
  gdpr:
    - Privacy policy in nl and en at /docs/privacy.md, linked in app and stores.
    - No consent banner needed on web if no cookies or trackers are set (verify, OQ-06).
security:
  - All endpoints HTTPS only, HSTS on web domain.
  - Pipeline secrets (Open-Meteo key, FCM service account) in Workers secrets; never in repo.
  - Place files are public by design and contain no secrets.
  - Dependency audit in CI (npm audit, Swift Package resolve check, Gradle dependency-check).
```

## 10. Non-functional requirements

```yaml
nfr:
  - id: NFR-001
    title: Cold start
    target: Main screen with cached data visible in under 1.0 s on iPhone 12 / Pixel 6.
  - id: NFR-002
    title: Place file latency
    target: p95 under 300 ms from European clients for cached files; under 3 s for synchronous builds.
  - id: NFR-003
    title: Cost
    target: Under €60/month at 1,000 MAU and under €250/month at 100,000 MAU, excluding developer accounts.
    assumption: true
  - id: NFR-004
    title: Upstream calls
    target: At most one weather API call per active city per refresh; never one per user.
  - id: NFR-005
    title: Accessibility
    target: WCAG 2.2 AA contrast for all text on sky panels (text shadow or scrim where needed); Dynamic Type / font scaling to 200%; VoiceOver and TalkBack labels on every sky panel ("Mama, Cebu, 23:40, 27 degrees, light rain").
  - id: NFR-006
    title: Offline
    target: All screens render from cache with no network; widgets keep correct time and sun-based sky for 24 hours.
  - id: NFR-007
    title: Localisation
    target: All user-facing strings in /docs/strings/<locale>.json; no hard-coded copy. Launch locales nl, en. RTL layout supported from v1 even if no RTL locale ships.
```

## 11. Milestones

```yaml
milestones:
  - id: M0
    name: Pipeline and data
    deliver: [schemas, place-file builder, cron jobs, important-days table with 20 countries, sky fixtures]
    exit: Place files build for 500 sample cities; schema validation passes; cost dashboard shows per-day upstream calls.
  - id: M1
    name: Web
    deliver: [landing page nl/en, /s/<city_id> sky card page, desktop place view]
    exit: Sky renders match fixtures; Lighthouse performance >= 90.
  - id: M2
    name: iOS MVP
    deliver: [F1, F2, F3, onboarding, settings, paywall, widgets, system integration (§6.6)]
    exit: TestFlight build passes all REQ acceptance tests marked automated.
  - id: M3
    name: Validation test (stop rule)
    deliver: 100 testers recruited from Dutch diaspora communities and one international student association
    exit:
      continue_if:
        - day30_widget_retention >= 0.40
        - week1_sky_card_send_rate >= 0.25
      else: stop or pivot (see /claude/product-decision.md)
    measurement: Self-reported in-app check at day 7 and day 30 (opt-in, anonymous, one tap); no tracking SDK.
  - id: M4
    name: Android MVP
    deliver: parity with M2
  - id: M5
    name: Public launch NL
    deliver: [store listings in launch_locales + next_locales (REQ-LOC-001), privacy policy, press kit]
```

## 12. Post-MVP backlog (not to be built in v1)

```yaml
backlog:
  - id: BL-01
    name: Fasting and prayer times
    summary: Iftar, suhoor and prayer times at a place, used in call badges. Computed from sun position with a selectable calculation method.
    cost: none
  - id: BL-02
    name: Visit countdown
    summary: "23 days until Cebu", with arrival-week forecast. Stored on device.
  - id: BL-03
    name: Printed postcard
    summary: Order a printed sky card posted to an address. Paid per card via a print partner.
  - id: BL-04
    name: Talk of the town
    summary: At most one neutral line per day per city (festival, team result, unusual weather, optional link to a public broadcaster). No article text; links only, pending legal check on EU press publishers' right.
  - id: BL-05
    name: Pair pass
    summary: Premium for one other person. Mechanism open (OQ-07).
  - id: BL-06
    name: Shared-sky moments
    summary: "You can both see the Moon right now."
  - id: BL-07
    name: Care alerts
    summary: Multi-day heat, cold, smoke and air-quality alerts for ageing parents.
  - id: BL-08
    name: Money lens (opt-in)
    summary: Exchange-rate trend and labelled transfer-provider comparison.
  - id: BL-09
    name: This day last year
    summary: Weather at the place on this date last year, from archives.
  - id: BL-10
    name: Kiss & Ride mode
    summary: Follow a train instead of a city, same file-per-object design.
  - id: BL-11
    name: City skylines
    summary: A recognisable skyline or landmark silhouette behind the sky, in the same atmospheric-minimalist style. Hand-made SVGs for the most-watched cities, served as static files per city_id; a plain horizon for every other city. No OSM/Overpass pipeline, no database, no server-side city search (keeps REQ-PLC-002 and REQ-PLC-004).
  - id: BL-12
    name: Scrub the sky
    summary: Drag across a sky panel or Their day to move through the next 24 hours (later: days); every place's sky, sun, moon and forecast weather follow the chosen moment. Computed on device by the sky model from the cached place file. Candidate signature feature; every time-zone competitor has a time dial, none moves a real sky.
    cost: none
  - id: BL-13
    name: Share a call time
    summary: Propose a call from Their day ("Sunday 10:00 for you") as a sky card whose /s/ link shows the time in the recipient's own zone and offers "add to calendar". The proposal travels in the link only; no server state.
  - id: BL-14
    name: Apple Watch
    summary: Complications and Smart Stack widgets showing a place's time, sky colour and call badge; places synced from the iPhone.
  - id: BL-15
    name: Sunset there
    summary: A quiet moment shortly before sunset or golden hour at a place ("The sun sets where Mama is in 20 minutes"), so the user can send a sky card at the right time. Computed on device from the sun model; no push, no pipeline change. Opt-in per place, at most once per place per week. Seen in OurSky (2026-12, golden-hour prompt).
    cost: none
  - id: BL-16
    name: Same weather
    summary: A moment when home and a place have the same notable weather at the same time ("It is snowing on both of you"). Computed on device from the home place file and the place's place file; only for rain, snow, fog and clear starry nights. Complements BL-06. Seen in OurSky (2026-12, same-conditions alert).
    cost: none
```

## 13. Open questions

```yaml
open_questions:
  - id: OQ-01
    q: Is "A Sky Away" available as an app-store name and trademark in the EU and Benelux?
    blocking: true
    blocks: M5
  - id: OQ-02
    q: First native platform iOS or Android, given Android's share among diaspora users in NL?
    blocking: false
    default: iOS
  - id: OQ-03
    q: Current Open-Meteo commercial pricing and call limits.
    blocking: false
    resolved: API Standard, €29/month, 1M calls/month, commercial use (checked 2026-12-11)
  - id: OQ-04
    q: GDACS reuse terms for commercial apps.
    blocking: false
    default: ship with flag hazards_gdacs off
  - id: OQ-05
    q: Is FCM acceptable under the privacy promise, or build a minimal own push relay (APNs + FCM direct) storing token→city_ids only?
    blocking: false
    default: FCM topics
  - id: OQ-06
    q: Does the web site need a consent banner under Dutch law given no cookies or trackers?
    blocking: false
  - id: OQ-07
    q: Pair pass mechanism without accounts (Family Sharing, offer codes, or gift purchase on web).
    blocking: false
    note: Family Sharing (REQ-PAY-003) covers a household. Still open for someone outside the family group.
  - id: OQ-08
    q: One free place or two? Test in M3.
    blocking: false
    resolved: 2 (owner, 2026-12-11)
  - id: OQ-09
    q: Sell outside the EU, EEA, UK and CH (customer scope), so pricing bands B and C apply?
    blocking: false
    note: Owner wants low prices in lower-income markets. Needs privacy-law and store-availability checks per country.
```

## 14. Definition of done (v1)

```yaml
definition_of_done:
  - All REQ-* acceptance criteria pass (automated tests in CI, manual items signed off in /docs/qa-checklist.md).
  - All NFR-* targets measured and recorded.
  - Sky fixtures pass identically in TypeScript, Swift and Kotlin.
  - Network capture of a full session shows only: GET place files, FCM topic traffic, store billing traffic.
  - Attribution visible in Settings > About.
  - Privacy policy published in nl and en.
  - OQ-01 and OQ-03 resolved.
```
