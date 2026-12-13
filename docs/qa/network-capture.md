# Network capture of a full session (T082)

Checks REQ-PLC-001 and spec §14: the app sends no personal data. A proxy records every request of
a full session, and the person's display name must appear in none of them.

## What passes

Every request in the capture goes to one of these hosts, for one of these reasons:

| Host | Requests | Why |
|------|----------|-----|
| `data.askyaway.app` | `GET /v1/places/<id>.json`, and in TestFlight builds `POST /v1/checkin/<round>/<question>/<answer>` with an empty body | Place files and the anonymous check-in counter |
| `*.googleapis.com`, `firebaseinstallations.googleapis.com`, `fcmtoken.googleapis.com`, `fcm.googleapis.com` | Token registration and topic subscriptions | Push via Firebase Cloud Messaging |
| `*.apple.com`, `*.mzstatic.com`, `*.itunes.apple.com` | Push, StoreKit, App Store | System traffic |

And:

- The display name (use a unique test name, see below) appears in no URL, header or body.
- The place-file requests carry only the city id. No query string, no cookies, no identifying
  headers beyond what `URLSession` sends by default.
- No request goes to Open-Meteo, MET Norway, Nager.Date or GeoNames from the app. Those links only
  open in Safari when tapped in the attributions.

Any other host, or the test name anywhere in the capture, is a fail.

## Set-up (Mac, iOS simulator)

1. Install mitmproxy if it is missing: `brew install mitmproxy`. Run `mitmdump` once and stop it,
   so it creates `~/.mitmproxy/mitmproxy-ca-cert.pem`.
2. Boot a fresh simulator (erase it first, so the run starts from a real install), then trust the
   proxy's certificate in it:
   `xcrun simctl keychain booted add-root-cert ~/.mitmproxy/mitmproxy-ca-cert.pem`.
3. Route the simulator through the proxy. The simulator uses the Mac's network settings, so either:
   - set the Mac's HTTP and HTTPS proxy to `127.0.0.1:8080` for the active network service
     (`networksetup -setwebproxy` and `-setsecurewebproxy`), and switch it off afterwards; or
   - use mitmproxy's local capture mode (`mitmdump --mode local:Simulator`), which needs a one-time
     approval of mitmproxy's network extension in System Settings.

   On Xcode 27.2 with the iOS 27.2 simulator only local mode works: the simulator ignored the Mac's
   proxy settings (a test run with them captured nothing from the app). Local mode captures every
   process of the simulator, so the capture also holds the simulator's own Apple traffic.

   Both change Mac system settings, so the owner approves this step first.
4. Start the capture: `mitmdump -w ~/Desktop/askyaway-capture.flow`.

## The session

Use a Release-like build of the app (the `SkyAway` scheme in Release, or Debug with the
`-checkIn` launch argument so the check-in card shows).

1. Install and open the app.
2. Onboarding: home city, then add a place for a person named `Zyxwa Test` (a name that cannot
   occur by chance) in another city. Allow notifications.
3. Add a second place from the main screen.
4. Push: send a test notification with `xcrun simctl push booted app.askyaway.ios <payload.json>`
   (a simulated push does not reach the network; a real FCM test message needs T081). Open it.
5. Share a sky card through the share sheet (cancel at the last step, so nothing is sent).
6. Answer the check-in card once (yes or no).
7. Wait a minute, then stop `mitmdump`.

## Checking the capture

```bash
mitmdump -nr ~/Desktop/askyaway-capture.flow --flow-detail 1 > ~/Desktop/askyaway-capture.txt
mitmdump -nr ~/Desktop/askyaway-capture.flow --flow-detail 4 | grep -ci "zyxwa"
```

The first gives one line per request: check every host against the table above. The second must
print `0`. Also search for the name URL-encoded and in base64 (`Wnl4d2E`), to rule out encoded
copies.

Record the result below. Do not commit the `.flow` file; it holds tokens.

## Results

| Date | Build | Device | Requests | Hosts seen | Display name found | Result |
|------|-------|--------|----------|------------|--------------------|--------|
| 2026-12-13 | Debug, `-checkIn -checkInDue day7`, branch at 933366f | iPhone 17 simulator, iOS 27.2, erased; Mac M4, Xcode 27.2, mitmproxy 12.3.1 local mode | 631 in all; 5 from the app | App: `data.askyaway.app` only. Simulator system: `*.apple.com`, `*.mzstatic.com`, `*.icloud.com` | No (0 hits for `Zyxwa`, URL-encoded, `Wnl4d2E`, in URLs, headers and decoded bodies) | Pass for the steps covered; push, FCM and share not covered (see below) |

Run of 2026-12-13 in detail (four runs, the same result each time; the table counts the fourth):

- The app's own requests, by user agent `SkyAway/1`: `GET /v1/places/3094802.json` and
  `GET /v1/places/1850147.json` (Kraków and Tokyo, again after a relaunch) and
  `POST /v1/checkin/day7/widget/yes` with an empty body (204). No query strings, no cookies, no
  headers beyond the `URLSession` defaults.
- No request went to Open-Meteo, MET Norway, Nager.Date or GeoNames.
- The rest is the simulator's own traffic, not the app's: App Store and media (`*.mzstatic.com`,
  `amp-api.media.apple.com`, `bag.itunes.apple.com`), software update (`updates.cdn-apple.com`,
  `mesu.apple.com`, `gdmf.apple.com`), Apple Maps (`gspe*-ssl.ls.apple.com`, user agent `geod`),
  and iCloud (`gateway.icloud.com` CloudKit for Apple containers such as `com.apple.trial` and
  `com.apple.shortcuts`, `calendars.icloud.com` holidays from `dataaccessd`, `setup.icloud.com` from
  `appleaccountd`). `*.icloud.com` is not in the table above, but none of it comes from the app,
  which has no iCloud entitlement.
- Not covered on the simulator:
  - FCM: Firebase asked for a token and declined ("No APNS token specified before fetching FCM
    Token"). Notification permission was granted (through the awake reminder toggle), but no APNs
    token arrived while local mode redirected the simulator's traffic, so there was no
    `*.googleapis.com` traffic to check.
  - Push: `xcrun simctl push` posts the notification to the notification centre without waking the
    app (it also refuses a payload without visible content), so no moment, sky card or share
    sheet followed. A real FCM message is needed (T081).
  - Share: not reached for that reason.
- Still to do on a device or TestFlight build: the push, FCM and share steps, with the same checks.
