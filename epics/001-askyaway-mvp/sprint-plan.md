---
epic_number: 001
epic_slug: 001-askyaway-mvp
total_sprints: 16
total_estimated_hours: 254
generated: 2026-12-06T00:00:00Z
source_spec: spec.md (v0.1.0, 2026-11-22)
plan_file: none (spec.md used directly; see "Inputs and assumptions")
---

# Sprint plan: 001-askyaway-mvp

## Overview

**Epic**: Epic 001 - A Sky Away v1 (MVP): pipeline, web, iOS, then Android
**Total sprints**: 16 (14 build sprints for M0–M2, 2 gated sprints for M4)
**Estimated effort**: 254 hours (114h on the dependency critical path for M0–M2, 166h with Android)
**Generated**: 2026-12-06

*Not from prototype - manual specification*

### Inputs and assumptions

- **No plan.md exists.** The workflow normally runs `/plan` first. `spec.md` already holds the
  architecture (§4), data contracts (§7), sky model (§8) and milestones (§11), so this breakdown
  works from it directly. Re-run `/plan` if you want research.md and a reuse analysis first.
- **Scope covers milestones M0, M1, M2 and M4.** M3 (validation test with 100 testers) and M5
  (public launch) are not engineering sprints. M3 is modelled as a **gate** in front of the
  Android sprints S13–S14: per §11, Android only starts if the M3 stop rule says continue.
- **Existing `src/`** (vanilla JS prototype: App, SkyDisplay, PersonCityModel,
  NotificationSystem) is treated as throwaway reference, not reused. The spec's repo layout
  (`/pipeline`, `/web`, `/ios`, `/android`) replaces it.
- **Estimates** assume one developer working with Claude Code agents.
- **Build hosts** (changed 2026-12-06): the dev machine is Windows with Swift 6.4.3 and JDK 17.
  S08 is now a Swift core package that builds and tests on Windows. Everything needing Xcode,
  SwiftUI, WidgetKit, StoreKit, a simulator or a device (S15, S09–S12) is marked
  **Requires macOS** and waits for a Mac or a macOS CI runner.

### Contracts locked

| Contract | File | Origin |
|----------|------|--------|
| Place file v1 | `contracts/schemas/place-file.v1.schema.json` | Verbatim from spec §7.1 |
| Important-days table v1 | `contracts/schemas/important-days.v1.schema.json` | Verbatim from spec §7.3 |
| Pipeline HTTP API v1 | `contracts/api/pipeline-v1.yaml` | Derived from spec §7.2 (adds 400 and the error body) |
| Push payload v1 | `contracts/schemas/push-payload.v1.schema.json` | **New**: makes REQ-MOM-002 concrete |
| Sky fixture v1 | `contracts/schemas/sky-fixture.v1.schema.json` | **New**: shape for §8.4 test vectors |
| City index v1 | `contracts/schemas/city-index.v1.schema.json` | **New**: on-device search index (REQ-PLC-002) |

The three **new** contracts are proposals, locked so that pipeline, web and native sprints can
run in parallel. Review them before `/implement-epic`. S01 publishes all six to `/schemas/`
(the canonical location named in spec §4).

### Sky-model decisions (settled 2026-12-06)

The product owner settled these on 2026-12-06. They fill gaps in spec §8 and do not change
it. S02 (T007) writes them into `docs/sky-model.md`. Every platform implements them exactly.

1. **Horizon colour**: one colour per altitude band, taken from the foreground tokens of the
   owner's visual-direction notes. It is interpolated like the gradient stops.

   | Band | Horizon |
   |------|---------|
   | night | `#171D36` |
   | dusk | `#282D49` |
   | civil_twilight | `#414E68` |
   | golden | `#414E68` |
   | day | `#466B69` |

   The weather modifiers that apply to the whole gradient (desaturate, darken) also apply to
   the horizon. The snow rule ("lighten bottom stop") does not.
2. **Colour operations** run in OKLab/OKLCH:
   - desaturate 45% multiplies OKLCH chroma by 0.55
   - darken 15% multiplies OKLab L by 0.85
   - lighten 10% multiplies OKLab L by 1.10, clamped to 1
   - modifiers apply in the order they are listed in §8.3
3. **Band interpolation between edges**: each band's colours are anchored at its upper edge
   (`max`), with one exception: `day` is anchored at 20° instead of 90°. That gives these
   anchors: night −18°, dusk −6°, civil_twilight 0°, golden 10°, day 20°.
   - Colours are flat below −18° and above 20°.
   - Between two anchors, colours are interpolated linearly in OKLab.
4. **Sun x position**: the viewer faces the equator. Azimuth is in degrees clockwise from north.
   - lat ≥ 0: `x = (az − 90) / 180`
   - lat < 0: `x = ((az − 270 + 360) mod 360) / 180`
   - The result is clamped to 0–1. It is `null` when the sun is not drawn.
5. **Sun and moon algorithms**:
   - Sun: NOAA solar position, with NOAA refraction correction applied to altitude. Sunrise and
     sunset are at −0.833°.
   - Moon: Meeus low-precision (Astronomical Algorithms, ch. 47, truncated series), geocentric,
     no refraction.
   - "Moon above horizon" means moon altitude > 0.
   - `moon_phase = ((λmoon − λsun) mod 360) / 360` (0 = new, 0.5 = full).
6. **Rounding**: OKLab → linear sRGB → sRGB transfer function → clamp each channel to 0–1 →
   `round_half_up(v × 255)` → uppercase hex. No gamut mapping beyond the clamp.
7. **Heavy cloud hides the sun and moon** (added 2026-12-06): when `cloud_cover >= 70`, no `sun`
   or `moon` overlay and `sun_x` is `null`. Colours are unchanged. Spec §8.3 updated to match.
8. **Moon azimuth and `moon_x`** (added 2026-12-06): the model outputs `moon_azimuth_deg` and
   `moon_x` (same mapping as `sun_x`, `null` when the moon is not drawn). sky-fixture.v1 updated.
   Renderers place the sun and moon on the hill surface (`horizon.v1.json` `body_placement`).

**Visual direction for renderers** (S07, S09, S10, S14): "atmospheric minimalism", as set out
in the same notes.
- **Shapes and gradients**: no outlines; soft gradients; few, simple shapes.
- **Layer order**: sky, sun/moon, stars, back clouds, front clouds, precipitation, fog, horizon.
- **Clouds are not ellipses** (owner decision 2026-12-06): every renderer draws the cumulus and
  stratus silhouettes and layouts in `assets/sky/clouds.v1.json` (paths use only M, L, C, Z, so
  SVG, SwiftUI and Android draw them natively). Cloud colour is derived from the sky gradient.
  At most two clouds per sky, clear of the time (top-left), in the flat style of the UI examples.
- **Curved horizon** (owner decision 2026-12-06): the ground is the gentle hill in
  `assets/sky/horizon.v1.json`, filled with the `horizon` colour and drawn after all overlays.
- **Motion**: slow, seamless loops (clouds 12–22 s, snow 7–12 s, rain about 1–2.5 s; sun halo
  "breathing" about 6 s). Animation uses only transform and opacity, and is off when the OS
  reduced-motion setting is on.
- **Widgets** are static frames.
- **Scope**: these are rendering rules only. They do not change sky-model output or the
  fixtures.

City skylines and landmarks ("Living Cities") are out of scope for v1. They are backlog item
BL-11 in spec §12.

---

## Sprint S01: contracts-and-scaffold

**Sprint number**: 1
**Estimated hours**: 6
**Complexity**: Low
**Dependencies**: None
**Execution layer**: 1

### Description

Set up the monorepo layout from spec §4 and publish the locked contracts. Every later sprint
builds against these files.

### Subsystems involved

- repo, CI, schemas

### Primary deliverables

- **Repo layout** - `/schemas`, `/fixtures/sky`, `/fixtures/place-files`, `/data`, `/pipeline`,
  `/web`, `/ios`, `/android`, `/docs`, `/tools`
- **Schemas** - the six locked contracts copied to `/schemas/`, plus a schema lint in CI
- **Sample place files** - 3 hand-written place files in `/fixtures/place-files/` that validate
  (Cebu, Kraków, Tromsø polar night), so client sprints never wait on the pipeline
- **String catalogue** - `/docs/strings/{en,nl}.json` with key conventions (`wx.*`, `moment.*`,
  `day.*`, `badge.*`, `onb.*`, `set.*`, `pay.*`) and a missing-key CI check (NFR-007)
- **CI skeleton** - GitHub Actions: schema validation, dependency audit placeholder (§9)

### Acceptance criteria

- All schemas compile under a draft 2020-12 validator in CI
- All `/fixtures/place-files/*.json` validate against `place-file.v1` and are < 24,000 bytes
- `en.json` and `nl.json` have identical key sets (CI check)

### Risks

- **Contract churn** (Medium)
  - Impact: changing a contract after layer 3 starts breaks parallel sprints
  - Mitigation: review the 3 new contracts before starting; any change after lock needs a
    version bump and a note in this file

---

## Sprint S02: sky-model-reference

**Sprint number**: 2
**Estimated hours**: 14
**Complexity**: High
**Dependencies**: S01
**Execution layer**: 2

### Description

TypeScript reference implementation of the sky model (§8) as a pure, dependency-free package
used by the pipeline (sun table) and web, and the generator for the 12 required fixtures. The
Swift and Kotlin ports in S08 and S13 must match its output byte for byte.

### Subsystems involved

- shared (TypeScript package `/packages/sky-model`)

### Primary deliverables

- **Solar position** - NOAA algorithm: altitude, azimuth, sunrise, sunset, polar day/night
- **Moon** - altitude and phase
- **Gradient engine** - altitude bands (§8.2), OKLab interpolation, weather modifiers (§8.3)
- **Fixture generator** - writes `/fixtures/sky/*.json` for the 12 named cases (§8.4) and
  validates them against `sky-fixture.v1`
- **docs/sky-model.md** - writes up the settled sky-model decisions listed above

### Acceptance criteria

- Sunrise/sunset within 2 minutes of NOAA reference values for all 12 fixture locations (REQ-DAY-001)
- Tromsø fixtures report `polar: night` / `polar: day` correctly
- All 12 fixtures present, schema-valid, and reproduce identically on re-generation
- 100% branch coverage on the modifier rules

### Risks

- **Fixture expectations become self-referential** (High)
  - Impact: fixtures generated by the code they test only catch regressions, not errors
  - Mitigation: check sun altitude and sunrise/sunset against NOAA's published calculator by
    hand for at least 4 fixtures; review gradient colours visually (contact sheet PNG)

---

## Sprint S03: city-index

**Sprint number**: 3
**Estimated hours**: 10
**Complexity**: Medium
**Dependencies**: S01
**Execution layer**: 2

### Description

Build the offline city search index from GeoNames cities1000 and a reference search function.
The index is shared by web, iOS and Android; the pipeline uses the id set for 404 checks.

### Subsystems involved

- tools (`/tools/city-index`), shared (`/packages/city-search`)

### Primary deliverables

- **Build script** - download cities1000 + admin1 codes, fold names, emit `city-index.v1`
  (gzipped and raw), report size
- **Reference search** - TypeScript implementation of the ranking in the contract's `x-search`
- **Golden tests** - shared `/fixtures/city-search.json` query → expected ids, reused by the
  Swift and Kotlin ports

### Acceptance criteria

- Offline query "Vanc" returns Vancouver (CA) then Vancouver (US-WA) as the top two (REQ-PLC-002)
- Diacritics fold: "krakow" finds Kraków, "tromso" finds Tromsø
- Index gzipped size recorded; target ≤ 4 MB (assumption, decide trade-off with alternate names)

### Risks

- **Bundle size** (Medium)
  - Impact: large app download, slow web first load
  - Mitigation: limit alternate names to en/nl/de and native; lazy-load on web

---

## Sprint S04: important-days

**Sprint number**: 4
**Estimated hours**: 10
**Complexity**: Medium
**Dependencies**: S01
**Execution layer**: 2

### Description

Compile the important-days rule table for 20 countries (M0) and a rule evaluator in TypeScript.

### Subsystems involved

- data (`/data/important-days.v1.json`), shared (`/packages/important-days`)

### Primary deliverables

- **Rule table** - 20 countries incl. the seed rules (§7.3), each with `source_url`
- **Evaluator** - fixed date, nth/last weekday, western and orthodox Easter offsets; FR
  Pentecost exception
- **Strings** - `day.*` name keys in en/nl

### Acceptance criteria

- Table validates against `important-days.v1`
- Evaluator unit tests: Mother's Day 2027 for NL (May 9), GB (Mar 7), FR (May 30), MX (May 10)
- FR rule moves to the first Sunday of June in a year when the last Sunday of May is Pentecost
- Each rule's `source_url` checked manually (manual, recorded in `docs/qa-checklist.md`)

### Risks

- **Wrong dates erode trust** (Medium)
  - Impact: a wrong Mother's Day reminder is very visible
  - Mitigation: manual source check per rule; test years 2026–2030

---

## Sprint S05: pipeline-core

**Sprint number**: 5
**Estimated hours**: 20
**Complexity**: High
**Dependencies**: S02, S03, S04
**Execution layer**: 3

### Description

Cloudflare Worker that builds and serves place files: weather fetch with fallback, sun table,
holidays and important days, R2 storage, KV registry and the two public endpoints.

### Subsystems involved

- pipeline (Cloudflare Workers, R2, KV), external APIs

### Primary deliverables

- **Weather adapters** - Open-Meteo (primary) and MET Norway (fallback, User-Agent set), mapped
  to `now` + 48 `hourly` entries; `summary_key` derivation from WMO code + is_day
- **Days builder** - Nager.Date public holidays filtered by admin1 match (REQ-DAY-004) merged with
  important days, 60-day window
- **Place-file builder** - assembles and schema-validates; enforces 24 KB cap
- **Endpoints** - `GET /v1/places/{city_id}.json` and `GET /v1/health` per `pipeline-v1.yaml`
- **Registry** - KV last_requested_at (date only); city id check against the S03 index

### Acceptance criteria

- Contract tests: every response validates against `pipeline-v1.yaml` and `place-file.v1`
- Fresh / stale / absent / build-fails paths covered with mocked upstreams (200, 200+rebuild,
  200 sync, 503)
- Route list test: no route accepts a request body (REQ-PLC-004)
- Response headers match §7.1 constraints
- At most one weather call per city per build (NFR-004), asserted by test
- p95 < 300 ms for cached files from an EU location (NFR-002, measured on staging)

### Risks

- **Open-Meteo commercial terms unknown** (High, OQ-03 blocks M5)
  - Impact: cost model and launch blocked
  - Mitigation: adapter interface keeps MET Norway as full fallback; resolve OQ-03 in parallel
- **Synchronous build timeout** (Medium)
  - Impact: 503 on first request for a new city
  - Mitigation: 8s budget, upstream calls in parallel, MET fallback on Open-Meteo timeout

---

## Sprint S06: pipeline-moments

**Sprint number**: 6
**Estimated hours**: 18
**Complexity**: High
**Dependencies**: S05
**Execution layer**: 4

### Description

Moment detection, per-city event logs, the three cron jobs and FCM topic delivery.

### Subsystems involved

- pipeline (cron triggers, R2 event logs), FCM

### Primary deliverables

- **Moment rules** - all 7 rules from §6.3.1, with 7-day dedupe (earthquake exempt)
- **Event log** - per city, 130-day retention; Open-Meteo historical fallback for first_snow
  while the log is younger than 120 days
- **Cron jobs** - refresh_active_cities, earthquake_watch (USGS all_hour, haversine radius),
  prune
- **FCM sender** - data-only message per `push-payload.v1`, service account from Workers secrets
- **GDACS adapter** behind flag `hazards_gdacs` (default off, OQ-04)
- **Cost signal** - `upstream_calls_today` in `/v1/health`

### Acceptance criteria

- Each rule has trigger and non-trigger fixture tests (REQ-MOM-001)
- Push payload contains only the 5 contract fields (REQ-MOM-002), asserted by schema test
- M0 exit: place files build for 500 sample cities in a staging run; all validate; health shows
  per-day upstream call counts

### Risks

- **Cron CPU limits at scale** (Medium)
  - Impact: refresh does not finish for many cities
  - Mitigation: fan out via Queues in batches; measure with the 500-city run
- **False-positive earthquakes** (Medium)
  - Impact: alarming severe notifications
  - Mitigation: use USGS reviewed status where present; table tests at the radius edges

---

## Sprint S07: web

**Sprint number**: 7
**Estimated hours**: 16
**Complexity**: Medium
**Dependencies**: S01, S02, S03
**Execution layer**: 3

### Description

Static site on Cloudflare Pages: landing page in nl/en, `/s/<city_id>` sky card page and the
desktop place view. Built against the locked place-file contract and the sample fixtures, so it
does not wait for the pipeline.

### Subsystems involved

- web (Astro or Vite, Cloudflare Pages)

### Primary deliverables

- **Sky renderer** - canvas/SVG drawing from the S02 package output
- **Landing page** - nl/en, no cookies, no trackers
- **/s/<city_id>** - current sky of that city plus install links (REQ-MOM-005)
- **Desktop place view** - city search (S03 index, lazy-loaded) and live sky

### Acceptance criteria

- Rendered skies match the 12 fixtures (visual regression, Playwright)
- Lighthouse performance ≥ 90 on landing and `/s/` pages (M1 exit)
- No cookies set and no third-party requests (Playwright network assertion; informs OQ-06)
- WCAG 2.2 AA text contrast on sky backgrounds (NFR-005)

### Risks

- **Static page vs live data** (Low)
  - Impact: `/s/` must show the current sky, not a build-time one
  - Mitigation: client-side fetch of the place file; static shell with OG image fallback

---

## Sprint S08: ios-core

**Sprint number**: 8
**Estimated hours**: 14
**Complexity**: High
**Dependencies**: S01, S02, S03
**Execution layer**: 3
**Build host**: Windows or macOS (Swift 6.x toolchain, `swift test`)

### Description

`SkyAwayCore`, a Swift package with no Apple-only frameworks (Foundation only; anything
platform-specific behind `#if canImport`). It holds the Swift port of the sky model and city
search, the place-file models, the cache and the fetch policy. It builds and tests on Windows
now and is consumed unchanged by the Xcode app and widget in S15.

### Subsystems involved

- ios (Swift package, Swift 5.10 language mode, swift-tools-version 5.10)

### Primary deliverables

- **SkyAwayCore package** - `/ios/SkyAwayCore`: sky model port, city search port,
  place-file Codable models, cache with an injectable directory, freshness rules (REQ-SKY-004)
- **CI job** - `swift test` on a Windows runner (and macOS when available)

### Acceptance criteria

- All 12 sky fixtures pass in XCTest with the same tolerances as TypeScript
- City search golden tests pass offline
- Sample place files decode; the fetch policy refetches at > 3h, on foreground and on push
- No network request contains place data (unit test on the request builder)
- Package builds with no Apple-only imports (`swift build` on Windows is the check)

### Risks

- **Floating-point drift between platforms** (High)
  - Impact: fixture mismatch, non-deterministic skies
  - Mitigation: use Double throughout; rounding rule from docs/sky-model.md; compare at the
    stated tolerance
- **Foundation differences on Windows** (Medium)
  - Impact: time zone, date formatting or JSON decoding behaves differently from Apple platforms
  - Mitigation: run the same tests on macOS CI as soon as it exists; avoid locale-dependent APIs

---

## Sprint S15: ios-app-shell

**Sprint number**: 15
**Estimated hours**: 6
**Complexity**: Medium
**Dependencies**: S08
**Execution layer**: 4
**Build host**: **Requires macOS** (Xcode 16+)

### Description

Xcode project (app + widget extension) consuming `SkyAwayCore`, with an app group, on-device
place storage and localisation. Split out of the original S08 so the core can be built on
Windows first.

### Subsystems involved

- ios (Xcode, SwiftUI, SwiftData, iOS 17)

### Primary deliverables

- **Xcode project** - app and widget extension targets, app group shared container
- **Place store** - SwiftData store for places (name, optional photo, city_id, waking window,
  order); OS backup only (REQ-PLC-004)
- **Localisation** - String Catalog generated from `/docs/strings`
- **macOS CI** - `xcodebuild test` on a simulator

### Acceptance criteria

- `SkyAwayCore` tests also pass on macOS
- App launches on the simulator and reads the cache from the app group
- Place store CRUD and reorder tests pass
- City search 4-char query < 30 ms on iPhone 12 (measured)

### Risks

- **No Mac available** (High)
  - Impact: S15 and everything after it on the iOS path waits
  - Mitigation: cloud Mac or Mac mini; or swap platform order (OQ-02)

---

## Sprint S09: ios-live-sky-and-their-day

**Sprint number**: 9
**Estimated hours**: 22
**Complexity**: High
**Dependencies**: S15
**Execution layer**: 5
**Build host**: **Requires macOS**

### Description

The F1 and F2 screens on iOS plus onboarding and settings.

### Subsystems involved

- ios (SwiftUI)

### Primary deliverables

- **Sky panel and main screen** - REQ-SKY-001, REQ-SKY-002, stale label (REQ-SKY-004)
- **Their day** - 24h daylight band, 4 forecast tiles, coming-up list (REQ-DAY-001, REQ-DAY-004)
- **Call window and badge** - REQ-DAY-002, REQ-DAY-003 as pure, table-tested functions
- **Onboarding** - "Who do you miss?" with live preview, home from device TZ, widget prompt
  (REQ-ONB-001, REQ-ONB-002)
- **Settings** - REQ-SET-001, attribution in About (§5)
- **Accessibility** - VoiceOver label per panel, Dynamic Type to 200%, RTL layout (NFR-005, NFR-007)

### Acceptance criteria

- Call window: Amsterdam/Cebu reference case gives 07:00–16:00 on 2026-11-30; no-overlap case;
  DST tests for last Sunday of March and October
- Badge logic table-driven tests
- Snapshot tests for the 12 fixtures (REQ-SKY-001)
- No permission dialog during onboarding (UI test, REQ-PLC-001)
- Cold start with cached data < 1.0 s on iPhone 12 (NFR-001, measured)

### Risks

- **Scope** (Medium)
  - Impact: 22h is the largest iOS sprint
  - Mitigation: settings and widget prompt can slip into S11 without blocking other sprints

---

## Sprint S10: ios-widgets

**Sprint number**: 10
**Estimated hours**: 14
**Complexity**: Medium
**Dependencies**: S15
**Execution layer**: 5
**Build host**: **Requires macOS**

### Description

WidgetKit home-screen (small, medium) and lock-screen (accessoryRectangular,
accessoryCircular) widgets with a precomputed 24h timeline.

### Subsystems involved

- ios (WidgetKit, App Intents for place selection)

### Primary deliverables

- **Timeline provider** - 96 entries at 15-minute steps from the cached place file
- **Widget views** - 4 families; place picker via App Intent
- **Tier hook** - lock-screen families report premium-only via a `TierProvider` protocol stub
  (implemented in S11)

### Acceptance criteria

- At most 1 timeline reload per hour requested (REQ-SKY-003)
- With network off for 12h, time and sun-based sky stay correct (test with injected clock)
- Snapshot tests per family

### Risks

- **WidgetKit memory limits** (Medium)
  - Impact: widget killed when rendering complex skies
  - Mitigation: render gradients natively, no bitmaps; keep the timeline under 30 MB

---

## Sprint S11: ios-moments-and-paywall

**Sprint number**: 11
**Estimated hours**: 22
**Complexity**: High
**Dependencies**: S09, S10
**Execution layer**: 6
**Build host**: **Requires macOS**

### Description

F3 on iOS (push topics, local notification text, rate limits, sky card), important-day
reminders, StoreKit 2 paywall and tier gating.

### Subsystems involved

- ios (FCM SDK, UserNotifications, StoreKit 2, ShareLink)

### Primary deliverables

- **Push** - FCM topic subscribe/unsubscribe per place city; payload parsing per
  `push-payload.v1`; notification text built locally with the display name (REQ-MOM-002)
- **Rate limiter** - 72h per place, 1 per month on free, severe always delivered
  (REQ-MOM-003, REQ-PAY-002)
- **Reminders** - local notifications 3 days before and on the morning, 09:00 home time (REQ-DAY-005)
- **Permission timing** - ask only when the first notification is ready (REQ-MOM-004)
- **Sky card** - on-device image, editable line, share sheet, link `https://<domain>/s/<city_id>`
  (REQ-MOM-005)
- **Paywall and tiers** - REQ-PAY-001, REQ-PLC-003 (1 free place, lock state on downgrade),
  lock-screen widgets premium

### Acceptance criteria

- Unit test: severe moment delivers on free tier with the monthly quota used up (REQ-PAY-002)
- Suppressed moments appear in Their day without a notification
- Share payload contains no display name unless typed (unit test)
- Adding a second place on free shows the paywall and creates nothing
- StoreKit configuration-file tests for the 3 products, restore, and downgrade

### Risks

- **FCM vs privacy label** (Medium, OQ-05)
  - Impact: "Data Not Collected" label may not hold
  - Mitigation: wrap the push layer behind a protocol so an own relay can replace FCM later

---

## Sprint S16: ios-reach-and-reminders

**Sprint number**: 16
**Estimated hours**: 16
**Complexity**: Medium
**Dependencies**: S11
**Execution layer**: 7
**Build host**: **Requires macOS**

### Description

Added 2026-12-08 after a review of the closest App Store competitors (owner decision): the
features they share that fit the non-goals. Siri and Shortcuts, StandBy, an awake reminder,
daylight-saving offset notices, Family Sharing and the locale pipeline for more languages.
Android equivalents follow in S14 as part of M4 parity, where the platform has them.

### Subsystems involved

- ios (App Intents, WidgetKit StandBy and Controls, UserNotifications, StoreKit 2, String Catalog)

### Primary deliverables

- **Awake reminder** - local notification when the call window opens, per place, off by default
  (REQ-DAY-006)
- **Offset-change notice** - Their day line and one notification before a DST change alters the
  time difference (REQ-DAY-007)
- **StandBy** - small and medium widgets polished for StandBy and night mode (REQ-SKY-005)
- **Siri, Shortcuts, Spotlight** - time, good-time-to-call and open-place intents (REQ-SYS-001)
- **Control** - Control Center and Lock Screen control on iOS 18+ (REQ-SYS-002)
- **Family Sharing** - family-shared entitlement unlocks premium (REQ-PAY-003)
- **Locales** - generator and checks for next_locales, RTL snapshots (REQ-LOC-001)

### Acceptance criteria

- Notice scheduling tests for Amsterdam vs Cebu, New York and Sydney pass
- Intent results correct offline for the seeded fixture places
- Family-shared transaction grants premium in the StoreKit configuration test
- RTL snapshots for ar pass with pseudo-localised strings

### Risks

- **Translation quality** (Medium)
  - Impact: emotional copy reads wrong in a language the owner does not speak
  - Mitigation: native-speaker review per locale before it ships (manual sign-off, REQ-LOC-001)
- **Family Sharing is irreversible per product** (Low)
  - Impact: cannot be switched off once enabled in App Store Connect
  - Mitigation: owner decision recorded 2026-12-08; enable when the products are created

---

## Sprint S12: integration-privacy-release-readiness

**Sprint number**: 12
**Estimated hours**: 14
**Complexity**: Medium
**Dependencies**: S06, S07, S11, S16
**Execution layer**: 8
**Build host**: **Requires macOS**

### Description

End-to-end checks across pipeline, web and iOS, privacy proof, docs and a TestFlight build
(M2 exit, input to the M3 gate).

### Subsystems involved

- all

### Primary deliverables

- **E2E** - staging pipeline → iOS place fetch → triggered test moment → push → sky card →
  `/s/<city_id>` on web
- **Network capture** - full session shows only place-file GETs, FCM traffic and store traffic
  (§14); display name never on the wire (REQ-PLC-001)
- **Docs** - `/docs/privacy.md` nl/en, `/docs/qa-checklist.md` with manual items signed off
- **NFR record** - NFR-001..007 measured and recorded
- **M3 kit** - opt-in one-tap day-7/day-30 check (§11), TestFlight build

### Acceptance criteria

- All automated REQ acceptance tests green in CI (M2 exit)
- Network capture report attached to the QA checklist
- Manual: fresh install to visible sky in ≤ 30 s (REQ-PLC-001)

---

## Sprint S13: android-foundation

**Sprint number**: 13
**Estimated hours**: 16
**Complexity**: High
**Dependencies**: S12 + **M3 gate** (continue_if day-30 widget retention ≥ 0.40 and week-1 sky card
send rate ≥ 0.25)
**Execution layer**: 9

### Description

Gradle project, Kotlin port of the sky model and city search, models, cache and place store.
Mirrors S08. Only starts after the M3 stop rule says continue.

**Started early (2026-12-13)**: the owner chose to start S13 before the M3 result, in parallel
with the M3 test period. If the stop rule says stop, Android work pauses there.

### Subsystems involved

- android (Kotlin, Compose, min SDK 26)

### Acceptance criteria

- All 12 sky fixtures and city-search golden tests pass in JUnit with the shared tolerances
- No network request contains place data

### Risks

- **Gate fails** (High)
  - Impact: S13–S14 are not built
  - Mitigation: none needed; this is the intended stop rule. OQ-02 could also swap the
    platform order before S08 starts.

---

## Sprint S14: android-parity

**Sprint number**: 14
**Estimated hours**: 36
**Complexity**: High
**Dependencies**: S13
**Execution layer**: 10

### Description

Feature parity with iOS (M4): F1, F2, F3, onboarding, settings, Glance widgets, WorkManager
refresh, Play Billing paywall. Can be split into 3 sprints (UI, widgets, moments + billing)
once S13 lands, if parallel workers are available.

### Acceptance criteria

- Same automated REQ tests as S09–S11, ported to JUnit/Compose UI tests
- TalkBack labels on every sky panel; font scaling to 200%
- Network capture matches the iOS result

---

## Execution strategy

### Execution layers

Sprints are organised into execution layers based on dependency analysis:

| Layer | Sprints | Estimated Hours | Can Execute Concurrently |
|-------|---------|-----------------|--------------------------|
| Layer 1 | S01 | 6h | No |
| Layer 2 | S02, S03, S04 | 14h | Yes (parallel) |
| Layer 3 | S05, S07, S08 | 20h | Yes (parallel) |
| Layer 4 | S06, S15 | 18h | Yes (parallel; the iOS shell requires macOS) |
| Layer 5 | S09, S10 | 22h | Yes (parallel; requires macOS) |
| Layer 6 | S11 | 22h | No (requires macOS) |
| Layer 7 | S16 | 16h | No (requires macOS) |
| Layer 8 | S12 | 14h | No (requires macOS) |
| Layer 9 | S13 | 16h | No (M3 gate) |
| Layer 10 | S14 | 36h | No |

Layer hours are the longest sprint in the layer.

**Execution rules**:

- All sprints in a layer can execute in parallel
- Layer N+1 cannot start until all sprints in Layer N complete
- With layer barriers: 132 hours of wall-clock work for Layers 1–8 (M0–M2) and 184 hours
  including Layers 9–10, plus the M3 test period (≥ 30 days)
- Maximum parallelisation: 3 concurrent sprints

Layer barriers are stricter than the dependency graph. S06 only needs S05, and S07 could
finish early, so a dependency-driven scheduler could run S06 alongside the iOS sprints without breaking
anything. Sprints marked "requires macOS" are skipped on the Windows host and do not block S06.

### Critical path analysis

**Critical path**: S01 → S02 → S08 → S15 → S09 → S11 → S16 → S12 → (M3 gate) → S13 → S14 (114h to M2, 166h total)
**Bottleneck sprint**: S09 and S11 (22h each, both on the path, no parallel slack)

```
L1  S01 ─┬─> S02 ─┬─> S05 ──> S06 ──────────────────────┐
         │        ├─> S07 ──────────────────────────────┤
         ├─> S03 ─┼─> S08 ──> S15 ─┬─> S09 ─┬─> S11 ──> S16 ─┼─> S12 ══M3══> S13 ──> S14
         └─> S04 ─┘                └─> S10 ─┘           │
                                                        │
         (S03 also feeds S05, S07; S04 feeds S05 only)
```

**Impact of delays**:

- If S02 delayed by 1 hour → total delay: 1 hour (feeds S05, S07, S08)
- If S09 or S11 delayed by 1 hour → total delay: 1 hour
- If S05 or S06 delayed → no total delay up to 26 hours of slack (S05+S06 = 38h vs
  S08+S15+S09+S11 = 64h)
- If S07 delayed → no total delay up to 48 hours of slack (16h vs 64h)

---

<sprint_plan>
  <sprints>
    <sprint id="S01" name="contracts-and-scaffold">
      <dependencies></dependencies>
      <estimated_hours>6</estimated_hours>
      <subsystems>repo, ci, schemas</subsystems>
      <contracts_locked>
        <api_contract>contracts/api/pipeline-v1.yaml</api_contract>
        <schema>contracts/schemas/place-file.v1.schema.json</schema>
        <schema>contracts/schemas/important-days.v1.schema.json</schema>
        <schema>contracts/schemas/push-payload.v1.schema.json</schema>
        <schema>contracts/schemas/sky-fixture.v1.schema.json</schema>
        <schema>contracts/schemas/city-index.v1.schema.json</schema>
      </contracts_locked>
    </sprint>
    <sprint id="S02" name="sky-model-reference">
      <dependencies>S01</dependencies>
      <estimated_hours>14</estimated_hours>
      <subsystems>shared</subsystems>
    </sprint>
    <sprint id="S03" name="city-index">
      <dependencies>S01</dependencies>
      <estimated_hours>10</estimated_hours>
      <subsystems>tools, shared</subsystems>
    </sprint>
    <sprint id="S04" name="important-days">
      <dependencies>S01</dependencies>
      <estimated_hours>10</estimated_hours>
      <subsystems>data, shared</subsystems>
    </sprint>
    <sprint id="S05" name="pipeline-core">
      <dependencies>S02, S03, S04</dependencies>
      <estimated_hours>20</estimated_hours>
      <subsystems>pipeline</subsystems>
    </sprint>
    <sprint id="S06" name="pipeline-moments">
      <dependencies>S05</dependencies>
      <estimated_hours>18</estimated_hours>
      <subsystems>pipeline, push</subsystems>
    </sprint>
    <sprint id="S07" name="web">
      <dependencies>S01, S02, S03</dependencies>
      <estimated_hours>16</estimated_hours>
      <subsystems>web</subsystems>
    </sprint>
    <sprint id="S08" name="ios-core">
      <dependencies>S01, S02, S03</dependencies>
      <estimated_hours>14</estimated_hours>
      <subsystems>ios</subsystems>
      <build_host>windows-or-macos</build_host>
    </sprint>
    <sprint id="S15" name="ios-app-shell">
      <dependencies>S08</dependencies>
      <estimated_hours>6</estimated_hours>
      <subsystems>ios</subsystems>
      <build_host>macos</build_host>
    </sprint>
    <sprint id="S09" name="ios-live-sky-and-their-day">
      <dependencies>S15</dependencies>
      <estimated_hours>22</estimated_hours>
      <subsystems>ios</subsystems>
      <build_host>macos</build_host>
    </sprint>
    <sprint id="S10" name="ios-widgets">
      <dependencies>S15</dependencies>
      <estimated_hours>14</estimated_hours>
      <subsystems>ios</subsystems>
      <build_host>macos</build_host>
    </sprint>
    <sprint id="S11" name="ios-moments-and-paywall">
      <dependencies>S09, S10</dependencies>
      <estimated_hours>22</estimated_hours>
      <subsystems>ios, push</subsystems>
      <build_host>macos</build_host>
    </sprint>
    <sprint id="S16" name="ios-reach-and-reminders">
      <dependencies>S11</dependencies>
      <estimated_hours>16</estimated_hours>
      <subsystems>ios</subsystems>
      <build_host>macos</build_host>
    </sprint>
    <sprint id="S12" name="integration-privacy-release-readiness">
      <dependencies>S06, S07, S11, S16</dependencies>
      <estimated_hours>14</estimated_hours>
      <subsystems>pipeline, web, ios</subsystems>
      <build_host>macos</build_host>
    </sprint>
    <sprint id="S13" name="android-foundation">
      <dependencies>S12</dependencies>
      <gate>M3</gate>
      <estimated_hours>16</estimated_hours>
      <subsystems>android</subsystems>
    </sprint>
    <sprint id="S14" name="android-parity">
      <dependencies>S13</dependencies>
      <estimated_hours>36</estimated_hours>
      <subsystems>android</subsystems>
    </sprint>
  </sprints>

  <execution_layers>
    <layer num="1"><sprint_ids>S01</sprint_ids><parallelizable>false</parallelizable></layer>
    <layer num="2"><sprint_ids>S02, S03, S04</sprint_ids><parallelizable>true</parallelizable><depends_on_layer>1</depends_on_layer></layer>
    <layer num="3"><sprint_ids>S05, S07, S08</sprint_ids><parallelizable>true</parallelizable><depends_on_layer>2</depends_on_layer></layer>
    <layer num="4"><sprint_ids>S06, S15</sprint_ids><parallelizable>true</parallelizable><depends_on_layer>3</depends_on_layer></layer>
    <layer num="5"><sprint_ids>S09, S10</sprint_ids><parallelizable>true</parallelizable><depends_on_layer>4</depends_on_layer></layer>
    <layer num="6"><sprint_ids>S11</sprint_ids><parallelizable>false</parallelizable><depends_on_layer>5</depends_on_layer></layer>
    <layer num="7"><sprint_ids>S16</sprint_ids><parallelizable>false</parallelizable><depends_on_layer>6</depends_on_layer></layer>
    <layer num="8"><sprint_ids>S12</sprint_ids><parallelizable>false</parallelizable><depends_on_layer>7</depends_on_layer></layer>
    <layer num="9"><sprint_ids>S13</sprint_ids><parallelizable>false</parallelizable><depends_on_layer>8</depends_on_layer><gate>M3</gate></layer>
    <layer num="10"><sprint_ids>S14</sprint_ids><parallelizable>false</parallelizable><depends_on_layer>9</depends_on_layer></layer>
  </execution_layers>
</sprint_plan>
