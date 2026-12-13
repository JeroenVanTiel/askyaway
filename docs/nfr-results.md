# NFR results

Measured results for the non-functional requirements in spec section 10. Rows stay empty until
measured; do not fill them with estimates.

## NFR-002 Place file latency

Target: p95 under 300 ms from European clients for cached files; under 3 s for synchronous builds.

| Date | Environment | Case | Client location | Method | Samples | p50 | p95 | Result |
|------|-------------|------|-----------------|--------|---------|-----|-----|--------|
| 2026-12-13 | production (data.askyaway.app, worker 2ce6764b) | cached | Netherlands, Windows 11 PC, Node 24 fetch | sequential GETs over 11 built place files | 200 | 64 ms | 98 ms (max 196 ms) | pass |
| 2026-12-13 | production (data.askyaway.app, worker 2ce6764b) | synchronous build | Netherlands, Windows 11 PC, Node 24 fetch | first GET of 10 cities with no place file (population rank 301-310) | 10 | 465 ms | 1,900 ms (max 1,900 ms) | pass |

Status: **measured, passes** (T084, S12). Times are full client round trips (connection, TLS on the
first request, body). All 210 requests returned 200. The two slowest builds were the first two of
the run (1.9 s and 1.7 s); the other eight took 261-522 ms. The ten test cities stay in the registry
and are refreshed by the cron until they age out after 7 days.

## NFR-003 Cost and NFR-004 Upstream calls

Targets: under 60 EUR/month at 1,000 MAU and under 250 EUR/month at 100,000 MAU (NFR-003); at most
one weather API call per active city per refresh (NFR-004).

| Date | Environment | Cities | Run duration | Upstream calls (open_meteo / nager / other) | Projected monthly cost | Result |
|------|-------------|--------|--------------|----------------------------------------------|------------------------|--------|
| 2026-12-13 | production (data.askyaway.app) | 10 (synchronous builds above) | 7.1 s for the builds, one at a time | open_meteo 9 / nager 8 / usgs 0 (from `/v1/health`, before and after) | not measured | NFR-004 pass; NFR-003 open |

Status: **NFR-004 measured on a small sample, NFR-003 not measured** (T044, S06; T084, S12). Ten
new cities cost at most one weather call each (9 for 10: one build shared a call or reused a fresh
forecast); holiday calls are per country and the USGS feed is shared. The full 500-city run was not
made against production, because those cities would stay active for 7 days and be refreshed by the
cron. Needs a Cloudflare account and a staging deploy. The tool is
ready: `npx tsx tools/m0-run.ts --base-url https://<staging-host>` (`--mock` only tests the tool).

## REQ-PLC-002 City search speed (T102)

Target: a 4-character query returns in under 30 ms on an iPhone 12, with the index loaded off the
main thread (`CityIndexLoader`, S15).

| Date | Device | Build | Query | Samples | Typical | Worst | Result |
|------|--------|-------|-------|---------|---------|-------|--------|
|      | iPhone 12 | Release |    |         |         |       |        |

Status: **not measured on the target device** (T102, S15). Needs a physical iPhone 12 (or a
device cloud) and an Apple developer account. The measurement is automated: run the
`SkyAwayPerformance` scheme (see "Running the device measurements" below) and copy the
`PERF T102` lines. `CitySearchPerformanceTests` times 16 four-character queries (median of 7 runs
each) and the slowest possible query (a full scan), and checks that the index load leaves the main
run loop turning. On a device it fails if any query is 30 ms or slower.

No device yet (2026-12-13): the owner has no iPhone, so this stays not measured until a
borrowed iPhone with Xcode or a device cloud is available. It does not block TestFlight; testers
cannot run these measurements.

Host reference only (not the target device), 2026-12-07, Mac (Apple silicon), `swift test` in
`ios/SkyAwayCore`, 172,274 rows: Release 3.2 ms typical ("vanc"), 4.6 ms full scan; Debug 57 ms
and 68 ms. The iOS 27.2 simulator in Debug measured a 72 ms median for 8 queries. Debug builds are
not representative.

Simulator reference (Performance configuration, iOS 27.2 simulator on the Mac, 2026-12-07): 1.7 ms
median, 5.3 ms worst over 16 queries; full scan 5.2 ms; index load 253 ms off the main thread.

## NFR-001 Cold start (T067)

Target: the main screen with cached data visible in under 1.0 s on an iPhone 12 (cold launch).

| Date | Device | Build | Places cached | Samples | Median | Worst | Result |
|------|--------|-------|---------------|---------|--------|-------|--------|
|      | iPhone 12 | Release |           |         |        |       |        |

Status: **not measured on the target device** (T067, S09). Needs a physical iPhone 12 (or a
device cloud) and an Apple developer account. No device yet (2026-12-13): see T102 above. The
measurement is automated in `LaunchPerformanceTests` (UI tests, run by the `SkyAwayPerformance` scheme):

- `testMainScreenWithCachedDataWithinOneSecond` seeds three cached places, then relaunches the app
  5 times. The app reports the time from process start (kernel start time) until the first
  panel has its cached place file on screen. On a device it fails if the median is 1.0 s or more.
- `testLaunchMetric` records Xcode's `XCTApplicationLaunchMetric` for the xcresult report.

Caveat: a relaunch after terminate is not a true cold start after a reboot (dyld and file caches
are warm). For the strict number, reboot the phone and profile one launch with Instruments
"App Launch".

Simulator reference (Performance configuration, 2026-12-07): median 2.9 s. The simulator start-up
path is not comparable to a device; this only shows the probe works.

What the app does to meet it: the place store and the place-file cache are read synchronously
from the app group at launch (`AppModel.reload`), the panels render from that cache, the city
index is only loaded by onboarding and the home-city picker, and the network refresh runs after
the first frame (`RootView.task`).

## REQ-SKY-003 Widget memory and reload budget (T072)

Targets: widget memory below the WidgetKit limit (about 30 MB) for all four families
(systemSmall, systemMedium, accessoryRectangular, accessoryCircular); timeline reloads over 24 h
logged at most 24 (the provider asks for `.after(now + 1 h)`).

| Date | Device | Build | Family | Peak memory | Reloads in 24 h | Result |
|------|--------|-------|--------|-------------|-----------------|--------|
|      |        | Release | systemSmall |        |                 |        |
|      |        | Release | systemMedium |       |                 |        |
|      |        | Release | accessoryRectangular | |              |        |
|      |        | Release | accessoryCircular |  |                 |        |

Status: **not measured on the target device** (T072, S10). Needs a physical iPhone and an Apple
developer account (app group registered). No device yet (2026-12-13): see T102 above.

- Memory, automated proxy: `WidgetMemoryTests` (run by the `SkyAwayPerformance` scheme) builds
  the full 24 h timeline for each of the three fixture places and renders all four families at @3x,
  and fails if the process footprint grows by 30 MB or more. It runs in the test process, not in
  the extension, so it leaves out the extension's own baseline. For the real number, attach the
  Xcode memory gauge or Instruments to `SkyAwayWidgetExtension` while the widgets render.
- Reloads, manual: leave the device for 24 h and count `getTimeline` calls for kind
  `app.askyaway.place` (Console.app, filter on the extension process and "timeline").

Simulator reference (Performance configuration, 2026-12-07): footprint grew by 0.6 MB.

What the code does (simulator, 2026-12-07): one timeline is 96 sky frames at 15-minute steps
(one `computeSky` each) and 1,440 one-minute entries that share those frames, so the HH:mm clock is
never stale; the sky is drawn natively (SwiftUI Canvas gradients and paths, no bitmaps) and widgets
draw a static frame. If the device shows memory pressure from the 1,440 entries, lower
`WidgetTimeline.entryStep` (SkyAwayKit/Widget/WidgetTimeline.swift).

## Running the device measurements

The `SkyAwayPerformance` scheme builds the optimised Performance configuration (Release plus a
debug-only seeder and launch probe) and runs `SkyAwayPerformanceTests` (T102, T072) and
`LaunchPerformanceTests` (T067). Thresholds are asserted on a device only; the simulator just
reports. Each test prints `PERF ...` lines and attaches them to the result bundle.

On a connected iPhone (the team id is not a secret, but keep it out of the repository):

```bash
cd ios && xcodebuild test -project SkyAway.xcodeproj -scheme SkyAwayPerformance \
  -destination 'platform=iOS,name=<device name>' \
  DEVELOPMENT_TEAM=<team id> -allowProvisioningUpdates -resultBundlePath /tmp/perf.xcresult
```

For a device cloud (AWS Device Farm, BrowserStack, Firebase Test Lab), build once with
`build-for-testing` for `generic/platform=iOS` and upload the app, the test runners and the
`.xctestrun` file from DerivedData `Build/Products`. Read the `PERF` lines from the test log.
