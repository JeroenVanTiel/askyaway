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
