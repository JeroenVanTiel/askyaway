# Network capture of a full session on Android (T099)

The Android counterpart of [network-capture.md](network-capture.md) (T082). It checks REQ-PLC-001 and
spec §14 (the app sends no personal data) and gives the answers for the Google Play data safety form.

## What passes

Every request from the app goes to one of these hosts, for one of these reasons:

| Host | Requests | Why |
|------|----------|-----|
| `data.askyaway.app` | `GET /v1/places/<id>.json` | Place files |
| `fcmregistrations.googleapis.com` | `POST /v1/projects/<project>/registrations/<registration id>/topicSubscriptions/city_<id>:subscribe` or `:unsubscribe`, empty body | Topic subscriptions for push (REQ-MOM-001) |
| `firebaseinstallations.googleapis.com` | Creating the Firebase installation, once per install | Push |

And:

- The display name (use a unique test name) appears in no URL, header or body, also not
  URL-encoded or in base64.
- The place-file requests carry only the city id: no query string, no cookies, only the default
  `HttpURLConnection` headers (`Accept`, `User-Agent`, `Accept-Encoding`).
- No request goes to Open-Meteo, MET Norway, Nager.Date or GeoNames.

Android's own connectivity checks (`www.google.com/gen_204`, `connectivitycheck.gstatic.com`) and
Google Play services traffic (FCM delivery, Play Billing) are system traffic, not the app's.

## Set-up (Windows, Android emulator)

1. Install mitmproxy into its own Python environment, outside the repository:
   `python -m venv %TEMP%\aw\mitm` and `%TEMP%\aw\mitm\Scripts\python -m pip install mitmproxy`.
2. Start the capture with its own config folder, so its CA key stays out of your user folder:
   `mitmdump --listen-host 127.0.0.1 -p 8089 --set confdir=<folder> -w <capture.flow>`. Port 8080
   was taken on the owner's PC.
3. Use a debug build. Only debug builds trust user-installed certificates
   (`android/app/src/debug`); release builds trust the system certificates only.
4. Copy `<folder>/mitmproxy-ca-cert.cer` to the emulator's Downloads, then install it in Settings:
   search "certificaat" → Certificaat installeren → CA-certificaat → Toch installeren → pick the
   file.
5. Point the emulator at the proxy: `adb shell settings put global http_proxy 10.0.2.2:8089`.
   The proxy also resolves the host names, so this works when the emulator's own DNS does not.

Steps 4 and 5 change emulator settings, so the owner approves them first. Undo them afterwards:
`adb shell settings delete global http_proxy`, and remove the certificate under Vertrouwde
inloggegevens → Gebruiker → mitmproxy → Verwijderen.

## The session

1. Open the app with no people, and add `Zyxwa Test` in Kraków through the normal screens.
2. Add a second person (`Qorvux Two`, Tokyo).
3. Open the first person's day, tap Verstuur deze lucht, open the share sheet and close it without
   sending.
4. Wait a minute, then stop `mitmdump`.

## Checking the capture

```bash
mitmdump -nr capture.flow --flow-detail 1
mitmdump -nr capture.flow --flow-detail 4 > capture.txt
grep -c -e Zyxwa -e Qorvux -e Wnl4d2E -e UW9ydnV4 capture.txt
```

The first lists the requests: check every host against the table above. The search must print `0`.
Do not commit the `.flow` file; it holds the FCM registration id and a Firebase auth token.

## Results

| Date | Build | Device | App requests | Hosts seen | Display name found | Result |
|------|-------|--------|--------------|------------|--------------------|--------|
| 2026-12-17 | Debug, branch at 3fa28e1 plus the widget fixes | Emulator, Android 17 (API 37), Google Play image; mitmproxy 12.3.2 on Windows 11 | 17: 4 place files, 13 topic calls | App: `data.askyaway.app`, `fcmregistrations.googleapis.com`. System: connectivity checks | No (0 hits for both test names, URL-encoded and base64, in the decoded capture and the raw file) | Pass for the steps covered |
| 2026-12-19 | Debug with topics tied to the notification permission (findings 1 and 2) | Emulator Pixel 8 Pro, Android 14 (API 34), Google Play image | See below | App: `data.askyaway.app`, `fcmregistrations.googleapis.com` | No | Pass |

Run of 2026-12-17 in detail:

- Place files: `281184` (Jerusalem, a place left from a widget test), `3094802` (Kraków) and
  `1850147` (Tokyo). User agent `Dalvik/2.1.0`, no cookies, no other headers.
- Topic calls: `city_281184` subscribe, later unsubscribe when that place was removed;
  `city_3094802` and `city_1850147` subscribe. The registration id is in the URL; the body is empty.
- No `firebaseinstallations.googleapis.com` request: the installation already existed from earlier
  runs on this emulator.
- Not covered: a push arriving (needs a real FCM message, T081), and Play Billing, which runs in
  Google Play services and does not go through the app's proxy settings.

Run of 2026-12-19, the permission check, one person in Kraków:

| Step | Firebase calls |
|------|----------------|
| Start with the permission off (topic left from the old build) | `city_3094802:unsubscribe`, once |
| Start again, permission still off | none |
| Permission granted (`pm grant`), start | `city_3094802:subscribe`, once |
| Permission revoked (`pm revoke`), start | `city_3094802:unsubscribe`, once |

Findings of 2026-12-17 (1 and 2 fixed on 2026-12-19):

1. **Duplicate topic calls.** `city_281184:subscribe` went out 8 times. Every change starts a
   `PushTopics.sync()` while earlier ones are still running, and each sees the topic as missing.
   Harmless (subscribing is idempotent) but wasteful. Fixed: syncs run one at a time (a mutex).
2. **Topics without notification permission.** Android subscribes to a topic for every place,
   with or without the notification permission (a push also refreshes the place file and shows the
   moment in Their day). `docs/privacy.md` says this happens only "if you allow notifications".
   Fixed in the code, as on iOS: topics only while notifications are allowed, and Firebase's
   auto-init is off in the manifest until the first subscription, so no registration exists before
   that. Turning notifications off unsubscribes every topic and turns auto-init off again. On
   Android 12 and older, notifications are on unless the user turns them off, so there the app
   subscribes from the first start.
3. **The privacy policy is iOS-only.** It mentions the iPhone, iCloud backup, Siri and Apple
   purchases. Google Play needs a policy that covers Android: Google Play purchases, and Android's
   own backup of app data (the manifest has `allowBackup="true"`).

## Google Play data safety answers

Based on this capture and the code (no analytics, no crash reporting, no account, no server-side
purchase check).

**Does the app collect or share any of the required user data types?** Yes.

**Is all of the user data encrypted in transit?** Yes (HTTPS only).

**Do you provide a way for users to request that their data is deleted?** The only collected item
is the Firebase installation id, tied to the install. Uninstalling the app or clearing its data
deletes it; Firebase deletes unused installations. Answer according to how the form words this for
data without an account, and mention support@askyaway.app.

| Data type | Collected | Shared | Why | Optional |
|-----------|-----------|--------|-----|----------|
| Device or other IDs (Firebase installation id, FCM registration id) | Yes | No: Google acts as a service provider | App functionality (push for moments) | Optional: only once the user allows notifications |
| Name, email, contacts, photos | No: names, photos and the phone number from contacts stay on the device | No | | |
| Location | No: the app sends city ids of places the user chose, not the device's location | No | | |
| Purchase history | No: Play Billing runs between the user and Google; the app checks Premium on the device | No | | |
| App activity, diagnostics, crash logs | No | No | | |

Notes:

- Data that only goes to Google through a Google service acting for the developer (FCM) counts as
  collected, not shared.
- Not collected: the IP address and device type Cloudflare sees when it serves a place file, which
  are not stored (privacy policy, "What reaches our server").
- Revisit this form when the check-in counter (`POST /v1/checkin/...`) comes to Android: it sends
  no identifier, like on iOS.
