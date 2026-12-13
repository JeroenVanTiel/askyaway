# Proposal: send this sky (always-available sky card)

Status: **approved by the owner on 2026-12-14** (Dutch button label changed to "Verstuur deze lucht").

## Why

Today a sky card opens only from a moment: a notification, or a line under "Moments" in Their day
(REQ-MOM-005). Moments are rare by design (REQ-MOM-003: at most one per place per 72 hours, and one
per month across all places on the free tier). So most users can send a sky only a few times a
year, even when they think of someone every day.

Sharing is also how new people find the app: every card carries the `/s/<city_id>` link with an
install link. A card that is always there makes that loop work daily instead of monthly.

## What changes

One button on Their day, **Send this sky**, opens the existing sky card screen for that place
without a moment. Everything after that is the screen that already exists on iOS and Android: the
image drawn on the device, the editable line, and "Send with your messenger".

| Part | Moment card (today) | Send this sky (new) |
|------|---------------------|---------------------|
| Opens from | Notification, Moments line | Button on Their day |
| Eyebrow | "A moment" (`card.eyebrow`) | None |
| Headline on screen | Moment body, with the name | "The sky where {name} is now" (new key) |
| Large title on the image | `card.title.<type>` ("First snow") | Current weather summary, the existing `wx.*` key ("Light drizzle") |
| City, local time, temperature | Yes | Yes |
| Default line | "Thinking of you." | Same |
| Warning note | Severe moments only | Never (there is no moment) |
| Signature, shared text, link | Unchanged | Unchanged |

It reuses all existing card rules:

- The image never contains the display name. The shared text is the user's line plus
  `https://askyaway.app/s/<city_id>`, nothing else (REQ-MOM-005).
- No new network request, no server state, no pipeline or web change. `/s/<city_id>` already shows
  the current sky of the city.
- Free on all tiers and not counted against the moment quota, like REQ-DAY-005 to REQ-DAY-007.
- It doesn't ask for notification permission.

## Proposed copy (needs your approval)

Only two new keys. The image title uses the approved `wx.*` weather summaries.

| Key | en | nl (please review) |
|-----|----|--------------------|
| `theirday.send_sky` | Send this sky | Verstuur deze lucht |
| `card.headline.now` | The sky where {name} is now | De lucht waar {name} nu is |

The button label is also its accessibility label. `{name}` is the place's display name, shown only
on the user's own screen, as with moment headlines.

## Proposed spec change (version 0.2.6 → 0.2.7)

New requirement in 6.2 Their day:

```yaml
- id: REQ-DAY-008
  title: Send this sky
  must: Their day has a "Send this sky" button that opens the sky card (REQ-MOM-005) for the place without a moment. The card shows the place's current sky, city, local time, temperature and current weather summary as its title. There is no eyebrow and no warning note.
  acceptance:
    - The share payload is the same as for a moment card - the user's line and https://<domain>/s/<city_id> - and contains no display name unless the user typed it.
    - Works offline from the cached place file. Shows the same stale state as Their day when the file is old.
    - Not counted against the moment quota (REQ-MOM-003). Available on free tier.
```

And in REQ-MOM-005, "A moment opens a sky card screen" becomes "A moment, or Send this sky
(REQ-DAY-008), opens a sky card screen".

## Later, built on this

Two backlog items already describe sending a card at a chosen moment. This button is the base they
would reuse:

- BL-13 Share a call time
- BL-15 Sunset there

## Effort

| Platform | Work | Estimate |
|----------|------|----------|
| Android | Button, a card model without a moment, two keys | about 2 h, here on Windows |
| iOS | The same, in SwiftUI | about 2 h, on the Mac |
| Web | None | 0 |
| Strings | Two keys in `en.json` and `nl.json` | Part of the above |
