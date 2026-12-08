# ios

The iOS app (spec section 4). Built with Xcode 16+ on macOS; the deployment target is iOS 17.

| Folder | Target | What |
|--------|--------|------|
| `MeanwhileCore/` | Swift package | Foundation-only sky model, city search, place-file cache (builds on Windows too) |
| `MeanwhileKit/` | framework | Code shared by app and widget: app group, place store, strings, sky renderer |
| `Meanwhile/` | app | SwiftUI app |
| `MeanwhileWidget/` | widget extension | WidgetKit widgets |
| `MeanwhileTests/`, `MeanwhileWidgetTests/`, `MeanwhileUITests/` | tests | unit and UI tests |
| `TestSupport/` | (both unit test targets) | repo-root lookup, snapshot helper |
| `Config/` | | entitlements, widget Info.plist |

The project uses folder-synchronised groups: add a Swift file to a folder and it joins that target,
with no `project.pbxproj` edit.

App group: `group.app.meanwhile.ios` (placeholder bundle ids `app.meanwhile.ios*` until the domain
is decided, OQ-01). Place files are cached in the group's `Library/Caches/PlaceFiles`; the place
store is in `Library/Application Support/Places.store`.

## Run the tests

```bash
gunzip -k data/city-index.v1.json.gz          # for MeanwhileCore's city tests
(cd ios/MeanwhileCore && swift test)
swift tools/gen-xcstrings.swift --check       # string catalog is up to date
cd ios && xcodebuild test -project Meanwhile.xcodeproj -scheme Meanwhile \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

Device measurements (T067 cold start, T102 city search, T072 widget memory) run in the
`MeanwhilePerformance` scheme; it uses the optimised Performance configuration. See "Running the
device measurements" in `docs/nfr-results.md`. The main `Meanwhile` scheme skips them.

## Purchases (StoreKit)

`Meanwhile/Meanwhile.storekit` holds the three products from spec §6.5 (EUR, storefront NLD):
`meanwhile.premium.yearly` 19.99, `meanwhile.premium.monthly` 2.99 and `meanwhile.premium.lifetime`
49.99. The Meanwhile scheme's Run action uses it, so purchases work in the simulator without App
Store Connect; `StoreTests` load it with `SKTestSession`. The products must also be created in App
Store Connect with the same ids before TestFlight (owner step). Verification is on device
(`Transaction` verification); there is no server.

## Debug launch arguments (Debug and Performance builds, compiled out of Release)

- `-premium` / `-free` force the tier. `-seedFixtures` implies premium (three places) unless `-free`.
- `-systemNotifications` uses the real notification center together with `-seedFixtures`.
- `-deliverTestMoment` delivers a synthetic severe moment for the first place a second after launch.
- `-resetStore` starts as a fresh install (empty place store and settings).
- `-seedFixtures` seeds three places from `fixtures/place-files/` into the store and cache. It reads
  the repo path, or the JSON in the environment variables `MW_SEED_cebu`, `MW_SEED_krakow` and
  `MW_SEED_tromso_polar_night` (the launch test sets these, so it also works on a device).

Snapshot references in `__Snapshots__/` were recorded on the iOS 27.2 simulator (app: iPhone 17,
widgets: iPhone 18 Pro). Re-record with `SNAPSHOT_RECORD=1` on another OS or device model.
