# android

A Sky Away for Android (S13, S14). Kotlin, Compose, min SDK 26.

| Module | What it holds |
|--------|---------------|
| `core` | Plain Kotlin (JVM): sky model and sky scene, city search, place files, screen and widget models. Tested without the Android SDK. |
| `app` | The Android app (Compose, min SDK 26, compile SDK 37.2) and its Glance home-screen widget. |
| `sky` | The sky painter on `android.graphics.Canvas`, with the art file from `/assets/sky`. Used by the app and the widget. |

The tests in `core` read the shared files in `/fixtures` (sky vectors, city-search golden file,
place files) directly, so they check against the same data as TypeScript and Swift.

## Running the tests

```powershell
cd android; .\gradlew.bat :core:test :app:testDebugUnitTest :app:assembleDebug
```

Java 17 is required. The Gradle wrapper downloads Gradle 9.9.4 on the first run and checks its
SHA-256. For the `app` and `sky` modules, `local.properties` (not committed) points
`sdk.dir` at the Android SDK, with `platforms/android-37.2`, `build-tools/37.0.0` and
`platform-tools` installed (`android sdk install ...` from the command-line tools).

The places file and photos are in the OS backup; the place-file cache is not
(`app/src/main/res/xml`, checked by `BackupRulesTest`).
