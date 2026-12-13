# android

A Sky Away for Android (S13, S14). Kotlin, Compose, min SDK 26.

| Module | What it holds |
|--------|---------------|
| `core` | Plain Kotlin (JVM): sky model, city search, place files. Tested without the Android SDK. |
| `app`, `widget` | Follow once the Android SDK is set up (T087). |

The tests in `core` read the shared files in `/fixtures` (sky vectors, city-search golden file,
place files) directly, so they check against the same data as TypeScript and Swift.

## Running the tests

```powershell
cd android; .\gradlew.bat :core:test
```

Java 17 is required. The Gradle wrapper downloads Gradle 9.9.4 on the first run and checks its
SHA-256. For the `app` and `widget` modules, `local.properties` (not committed) points
`sdk.dir` at the Android SDK.
