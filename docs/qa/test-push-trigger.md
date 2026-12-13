# Proposal: protected test-moment trigger (T081)

Status: **proposal, waiting for owner approval**. Nothing here is built yet.

## Why

T081 needs a real moment to travel the whole path: pipeline → FCM → device → notification text
built on the device → sky card → shared link. Real moments (snow, storms, earthquakes) cannot be
made to happen on demand. The network capture (T082) also needs a real FCM push; it currently uses
`xcrun simctl push`, which never touches the network.

## What it is

One protected route on the live worker, which sends a made-up moment to a test-only topic.

```
POST https://data.askyaway.app/v1/test/moment
Authorization: Bearer <TEST_PUSH_TOKEN>
Content-Type: application/json

{ "city_id": "2759794", "type": "storm", "severity": "normal" }
```

- It sends the normal push payload (`v`, `city_id`, `moment_id`, `type`, `severity`), unchanged.
  `moment_id` is `qa-<unix seconds>`, so each test is new to the device's moment ledger.
- It sends to the topic `city_<id>_qa`, never to `city_<id>`. Real users never subscribe to `_qa`
  topics, so a test cannot reach them.
- `type` must be one of the moment types (`first_snow`, `heat_wave`, `cold_snap`, `storm`,
  `earthquake`, `hazard_alert`, `holiday_tomorrow`); `severity` is `normal` or `severe`.
- The answer is `202` with the `moment_id`, or `400` for a bad body.

## How it is protected

| Guard | Detail |
|-------|--------|
| Off by default | When the `TEST_PUSH_TOKEN` secret is not set, the route answers `404`, like any unknown path. |
| Secret token | You create the token on your own PC and store it with `wrangler secret put`. It never appears in chat, code, `wrangler.toml` or logs. The worker compares it in constant time. |
| Wrong token | `404` as well, so the route cannot be discovered. |
| Rate limit | At most 20 test pushes per hour (a KV counter). Above that, `429`. |
| Test topic only | Even with a leaked token, only devices running a test build can get the push (see below). |
| Easy to switch off | `npx wrangler secret delete TEST_PUSH_TOKEN` turns the route off at once. |

## App change

Test builds only (the same check as the check-in card: TestFlight, or Debug with a launch
argument) also subscribe to `city_<id>_qa` for every place they follow. App Store builds never
do. The push handler needs no change: it reads `city_id` from the payload, as it does now.
`FCMPushTransport.isTopic` already accepts `city_<id>_qa`.

## How you would use it

1. Once, on your PC: create a token and store it as a worker secret.

   ```powershell
   node -e "console.log(require('crypto').randomBytes(32).toString('base64url'))"
   ```

   ```powershell
   cd pipeline; npx wrangler secret put TEST_PUSH_TOKEN
   ```

   Paste the token when wrangler asks, and keep it in your password manager.
2. To send a test moment: set the token in your shell and run the helper.

   ```powershell
   $env:TEST_PUSH_TOKEN = "<from your password manager>"; npx tsx tools/e2e/send-test-moment.ts --city 2759794 --type storm
   ```

3. When testing is done: `npx wrangler secret delete TEST_PUSH_TOKEN`.

Claude and the Mac session never see the token. You run step 2 when a test needs a push, or set
the token yourself in a terminal on the machine running the test.

## What gets built (after approval)

- `pipeline/src/test-moment.ts` and the route in `routes.ts`, with tests: `404` without the
  secret and with a wrong token, the rate limit, the body check, and the topic always ending in
  `_qa`.
- `schemas/pipeline-v1.yaml`: the route, marked test-only.
- iOS: the `_qa` topic subscriptions in test builds, with unit tests showing App Store builds
  never subscribe.
- `tools/e2e/send-test-moment.ts` and `tools/e2e/moment-flow.md` (the T081 walk-through:
  push → notification → card → share link opens `askyaway.app/s/<city_id>`).
- The worker needs a new deploy (`npx wrangler deploy`), which you run.

## Privacy

No new data: the payload is the same ids-and-enums message the cron sends. The privacy policy
does not change.

## Choices for you

- **Production worker.** There is no staging worker. The test topic and the token are what keep it
  safe on production. A separate staging worker would mean a second deploy, a second KV/R2 and a
  second Firebase setup; not worth it now.
- **No time limit.** The route works while the secret exists. Deleting the secret after testing is
  the off switch.
