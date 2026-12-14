# App Store media for iOS

Screenshots for the 6.9" iPhone (1320×2868, iPhone 17 Pro Max simulator, iOS 27.2), in English
(`screenshots/en/`) and Dutch (`screenshots/nl/`), each in light and dark appearance. They carry no
captions. The app is iPhone only, so there are no iPad shots.

| File | Screen |
|---|---|
| `01-main` | Main screen: day, rain at dusk, snow |
| `02-main-more` | Main screen scrolled: snow, clear night, thunderstorm |
| `03-their-day` | Their day for Mama in Cebu City |
| `04-their-day-send` | Their day scrolled: forecast tiles, Send this sky, Coming up |
| `05-send-this-sky` | The sky card from Send this sky |
| `06-widget` | The medium widget on the home screen |
| `07-onboarding` | Onboarding with a name and a city |

All names are made up. The skies come from the DEBUG demo seed (`-seedDemoWorld`) with the clock
pinned to 09:41 in Amsterdam (`-demoNow 2026-12-14T08:41:00Z`), matching the status bar override
(`xcrun simctl status_bar booted override --time 9:41 --batteryState charged --batteryLevel 100
--cellularBars 4`). The widget follows the real clock, and onboarding shows the real time in Kraków.

To make them again, run `SkyAwayUITests/StoreScreenshotTour` with `TEST_RUNNER_MW_STORE=1` (and
`TEST_RUNNER_MW_DEMO_LANG=nl` for Dutch) and export the attachments with
`xcrun xcresulttool export attachments`. The widget shot is taken from the host with
`xcrun simctl io booted screenshot` after the test adds the widget and the test runner app is
removed; host screenshots have an alpha channel, which App Store Connect does not accept, so they
are flattened first.
