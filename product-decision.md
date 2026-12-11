> **Name note (2026-12-11):** "Meanwhile" was the working title of the concept in this document. The app is now called **A Sky Away**; the text below is kept as it was written.

# Product decision record

Last updated 13 November 2026.

## Current decision

Build **Meanwhile** (working title, not trademark-checked): a live window on your phone to the places where the people you miss are — their sky, local time and what kind of day it is there. Tagline: "Meanwhile, where they are."

Positioning: families separated by borders first (migrants, international students), then couples and friends. The calm opposite of location sharing: you pick a city, not a person.

## Scope (decided 13 November 2026)

- Keep: cheap, private, buildable and maintainable by a solo founder.
- Dropped: the aim of a worldwide number-one app.
- Boundary: customers in the EU/EEA, the UK and Switzerland. Customers are bounded, data is not: the cities people watch may be anywhere.
- Launch order: one language market at a time, Dutch first, then German or English.
- The current brief is `claude/brief-v2.md`. The Project description still shows brief v1.

## History

**Round one (12 November 2026).** 20 concepts under brief v1; Meanwhile won with 68.75. Full report: https://claude.ai/artifact/JDSSj3LENk2vv3K2kmxQE3. The owner kept only Meanwhile; the other 19 concepts (Whenly, Huh?, Feelcast, Look Up and the rest) are discarded and should not be proposed again.

**Round two (13 November 2026).** 20 new concepts under brief v2, in `claude/round-2-concepts.md`. Meanwhile re-scored at 66.25 and stays the pick. Top new concepts:

1. Kiss & Ride 64.25 — follow their train, not their phone. Same design as Meanwhile (one file per train). Treat as a second act: a later mode or sister app.
2. Sunward 60.00 — the nearest sunshine reachable by train today.
3. Clearway 59.00 — every sticker, registration and toll a European road trip needs. Best revenue per use.

## Meanwhile MVP (three features)

1. Live sky widget per place (sun position + current weather, local time, temperature).
2. Their day: next 24 hours there, overlap of waking hours, next public holiday or important day (e.g. Mother's Day in their country).
3. Moments: a few notifications a month (first snow, storm, heat wave, earthquake, holiday tomorrow), each with a one-tap sky card sent through the user's own messenger.

Left out on purpose: location sharing, chat/feeds, accounts, a general weather app, AI assistant, ads.

## Architecture in one paragraph

All logic runs once per city on the server; apps only draw. Scheduled workers build one versioned place file (JSON) per watched city every 3–4 hours and publish it to object storage behind a CDN. One push topic per city. Native clients (SwiftUI + WidgetKit, Kotlin + Compose + Glance) and a static web site with a page per city. No user table, no accounts, no location permission; names and photos stay on the device.

Data: IANA time zones, computed sun/moon, Open-Meteo (commercial plan) with MET Norway as second source, GeoNames, Nager.Date and OpenHolidays, own important-days table, USGS, GDACS (licence check needed), national warning feeds, Frankfurter exchange rates.

## Business model (assumptions, from round one, in dollars, not yet reworked for Europe)

- Free: 1 place, home-screen widget, their day, important-day reminders, severe hazard alerts (never paywalled).
- Premium: $2.99/month, $19.99/year, $49.99 lifetime — unlimited places, lock-screen/watch/desk widgets, all moments, pair pass for one other person.
- Opt-in money lens with labelled referrals (money transfer, flights home).
- Base case $0.43 revenue per monthly user per year; infrastructure about $45/month at 1,000 users, $180 at 100,000, $500 at 1 million.
- Founder salary of $65,000 needs about 156,000 monthly users (base case).

## Stop rule before building further

Run a 100-person test. Continue only if at least 40% still have the widget placed on day 30 and at least 25% send a sky card in week one. If it fails, the alternatives are now the round-two concepts: Kiss & Ride (closest in spirit) or Clearway (revenue).

## Open items

- Rework Meanwhile's blueprint for the Europe boundary: euro pricing, Dutch launch, corridors that start in the Netherlands.
- Trademark and app-store name check for "Meanwhile".
- Confirm current Open-Meteo commercial pricing and GDACS reuse terms.
- Decide one free place versus two.
- Move round two into the report document once the document connector is reachable again.
