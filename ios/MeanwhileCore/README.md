# MeanwhileCore

Foundation-only Swift package shared by the iOS app and widget (S15): sky model port, city search
port, place-file models, cache and fetch policy. No Apple-only frameworks, so it builds and tests
on Windows, Linux and macOS.

- swift-tools-version 5.10, Swift 5 language mode, iOS 17 / macOS 14.
- Library product `MeanwhileCore`, test target `MeanwhileCoreTests` (XCTest).

## Run the tests

```bash
npm ci
npm run city-index:raw      # writes data/city-index.v1.json (gitignored); Foundation has no gzip
cd ios/MeanwhileCore
swift test
```

Tests do not copy fixtures. They locate the repo root from `#filePath` and read `/fixtures` and
`/data` directly. The loader takes already-decompressed data (gunzip is the app's job).

On Windows the Swift toolchain must be on `PATH` (and `SDKROOT` set); see the `swift-core` job in
`.github/workflows/ci.yml`.
