# NFR results

Measured results for the non-functional requirements in spec section 10. Rows stay empty until
measured; do not fill them with estimates.

## NFR-002 Place file latency

Target: p95 under 300 ms from European clients for cached files; under 3 s for synchronous builds.

| Date | Environment | Case | Client location | Method | Samples | p50 | p95 | Result |
|------|-------------|------|-----------------|--------|---------|-----|-----|--------|
|      |             | cached |               |        |         |     |     |        |
|      |             | synchronous build |      |        |         |     |     |        |

Status: **not measured** (T035, S05). Needs a Cloudflare account, a staging deploy and an EU
latency measurement.

## NFR-003 Cost and NFR-004 Upstream calls

Targets: under 60 EUR/month at 1,000 MAU and under 250 EUR/month at 100,000 MAU (NFR-003); at most
one weather API call per active city per refresh (NFR-004).

| Date | Environment | Cities | Run duration | Upstream calls (open_meteo / nager / other) | Projected monthly cost | Result |
|------|-------------|--------|--------------|----------------------------------------------|------------------------|--------|
|      |             |        |              |                                              |                        |        |

Status: **not measured** (T044, S06). Needs a Cloudflare account and a staging deploy. The tool is
ready: `npx tsx tools/m0-run.ts --base-url https://<staging-host>` (`--mock` only tests the tool).

## REQ-PLC-002 City search speed (T102)

Target: a 4-character query returns in under 30 ms on an iPhone 12, with the index loaded off the
main thread (`CityIndexLoader`, S15).

| Date | Device | Build | Query | Samples | Typical | Worst | Result |
|------|--------|-------|-------|---------|---------|-------|--------|
|      | iPhone 12 | Release |    |         |         |       |        |

Status: **not measured** (T102, S15). Needs a physical iPhone 12 and an Apple developer account
to install a Release build. Run `CityIndexLoaderTests.testFourCharacterQueryTimingOnSimulator`
on the device (it prints the timings) or profile with Instruments.

Host reference only (not the target device), 2026-12-07, Mac (Apple silicon), `swift test` in
`ios/MeanwhileCore`, 172,274 rows: Release 3.2 ms typical ("vanc"), 4.6 ms full scan; Debug 57 ms
and 68 ms. The iOS 27.2 simulator in Debug measured a 72 ms median for 8 queries. Debug builds are
not representative.

## NFR-001 Cold start (T067)

Target: the main screen with cached data visible in under 1.0 s on an iPhone 12 (cold launch).

| Date | Device | Build | Places cached | Samples | Median | Worst | Result |
|------|--------|-------|---------------|---------|--------|-------|--------|
|      | iPhone 12 | Release |           |         |        |       |        |

Status: **not measured** (T067, S09). Needs a physical iPhone 12 and an Apple developer account to
install a Release build. How to measure: add one to three places (or launch a Debug build once with
`-seedFixtures` to fill the cache, then install Release over it), force-quit, then profile with
Instruments "App Launch" and read the time to the first frame of the main screen; repeat 5 times.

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

Status: **not measured** (T072, S10). Needs a physical iPhone and an Apple developer account (app
group registered) to install a Release build. Add one widget of each family, then:

- Memory: attach Instruments (Allocations or the Xcode memory gauge) to
  `MeanwhileWidgetExtension` while the widgets render; note the peak per family.
- Reloads: leave the device for 24 h and count `getTimeline` calls for kind
  `app.meanwhile.place` (Console.app, filter on the extension process and "timeline").

What the code does (simulator, 2026-12-07): one timeline is 96 sky frames at 15-minute steps
(one `computeSky` each) and 1,440 one-minute entries that share those frames, so the HH:mm clock is
never stale; the sky is drawn natively (SwiftUI Canvas gradients and paths, no bitmaps) and widgets
draw a static frame. If the device shows memory pressure from the 1,440 entries, lower
`WidgetTimeline.entryStep` (MeanwhileKit/Widget/WidgetTimeline.swift).
