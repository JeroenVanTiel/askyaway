# Pricing

The decision behind spec §6.5, taken by the owner on 2026-12-11.

## Model

- **Free is complete for a small family:**
  - two people
  - home-screen widgets, Their day and reminders
  - unlimited sky cards
  - severe alerts, always
  - one notable moment a month
- **Sending sky cards is never paid.** Every card links to askyaway.app, so sending is how new people
  find the app.
- **Premium buys more of what people already like:**
  - unlimited people
  - lock-screen widgets
  - every moment
  - later perhaps the time scrub, your own photo on a sky card and alternate app icons
- **Prices are low on purpose.** The goal is wide adoption, also in lower-income markets: the app works in
  both directions, and the family member abroad is often the one in the lower-income country.

| Product | Band A price | Note |
|---|---|---|
| Yearly | €9.99 | Shown first, 14-day free trial |
| Monthly | €1.49 | For short separations; makes yearly the clear choice |
| Lifetime | €24.99 | €19.99 founders price for the first two months after launch |

Regional bands are set by hand per storefront:

| Band | Share of the A price | Examples |
|---|---|---|
| A | 100 % | EU, EEA, UK, CH, US, CA, AU, JP |
| B | about 60 % | PL, TR, BR, MX, ZA, MY, TH |
| C | about 35 %, never below the store minimum | PH, IN, ID, VN, PK, BD, NG, EG, SR |

## Free trial

14 days, on the yearly plan only:
- Moments are rare by design and the widget habit takes time, so a week often shows too little. A month
  makes forgotten trials, refunds and bad reviews more likely.
- Apple allows one introductory offer per person per subscription group, so the trial steers people to yearly.
- A local reminder two days before the end keeps it honest.
- The paywall says "Cancel before the trial ends and you won't be charged", not "cancel any time":
  cancelling stops the next renewal and doesn't refund a payment already made.

## Competitors (checked 2026-12-11)

| App | Free | Paid |
|---|---|---|
| OurSky (iOS, closest) | 1 other person | Premium, up to 7 people: $4.99 and $39.99 products |
| Same Sky (iOS, coming soon) | Everything | None |
| Sky for Two (iOS) | Daily loop | $39.99 a year |
| World Clock Time Zone Widget (iOS) | Basic | $1.99–6.99 a month, $9.99–29.99 a year, lifetime $49.99–99.99 |
| Widgetable (iOS, Android) | With ads | About $19.99 a year |
| Between | Free core | Plus from $2.99 a month, $26.99 lifetime |
| Paired | 1 question a day | About $75–80 a year |

Almost all of them need both people to install the app and pair, and often to share their location.
A Sky Away needs nothing from the other person. That is the main difference to lead with.

## Costs and break-even

| Cost | Per year |
|---|---|
| Apple Developer Program | €99 |
| Domains | about €35 |
| Open-Meteo API Standard (€29 a month) | €348 |
| Cloudflare Workers | about €60 |
| **Total** | **about €550** |

Assumptions:
- Paying users split 50/25/25 over bands A, B and C.
- About 21 % VAT and the 15 % small-business store fee.

On those, a yearly subscriber brings about €5.20 net. About 115 paying users cover the running costs. At
100,000 monthly users (costs capped at €250 a month by NFR-003), about 0.6 % paying covers them.

## Still open

- **OQ-07, a gift for someone outside the family.** For example, a lifetime purchase could include one
  premium code. Check whether Apple's offer codes support this.
- **OQ-09, selling outside the EU, EEA, UK and CH.** Bands B and C only apply once that is decided.
