# Sky assets

**Current: `sky.v3.json`** (sky art v3, owner approval 2026-12-11; design in `docs/design/sky-v3/`).
It holds the shapes and motion of every weather type: which clouds sit in the upper and lower lane,
the shared cloud loop, rain, snow, hail, thunder, heat, fog, the sun and moon, and the five
landscapes (hills, mountains, coast, dunes, city). Colours that follow the light come from the sky
model (`gradient`, `horizon` as the ground, `cloud`, `cloud_grey`, `fog`). The web
(`web/src/lib/sky-svg.ts`) and iOS renderers read this one file. Lengths are design units: the
card is 280 wide and 140 is the size unit. Widgets and reduced motion show the frame at
`design.still_s` seconds.

The rest of this file describes the v1 assets, which only the contact-sheet tool still uses.

`clouds.v1.json` holds the cloud silhouettes and layouts for the `clouds_light` and
`clouds_heavy` overlays. The web, iOS and Android renderers all draw from this one file, so
clouds look the same everywhere. Owner decisions (2026-12-06): clouds are never ellipses, they
look like clouds in the flat, calm style of the UI examples (`A Sky Away — UI example-png/`),
there are at most two per sky, and they stay clear of the time in the top-left. Overcast comes
mostly from the desaturated gradient, not from more clouds.

- Paths use only absolute `M`, `L`, `C` and `Z` commands, so they map directly onto SVG,
  SwiftUI `Path` and Android `Path`.
- `layouts` gives each cloud's position and width as a fraction of the sky area; draw them in
  order (back to front).
- `tones` derives the cloud colour from the computed gradient, so clouds follow day and night.
- `layouts_wide` in `clouds.v1.json` is for wide (5:3) sky cards with the name, the big time and
  the weather line over the sky, as in the UI examples: every cloud sits right of half the width.
- `horizon.v1.json` holds the ground: a gentle curved hill (owner decision 2026-12-06), filled
  with the sky model's `horizon` colour and drawn last, so a low sun sets behind it.
  `body_placement` says how high to draw the sun and moon: altitude is measured from the hill
  surface at the body's own x (`sun_x`, `moon_x`), so at 0 degrees it sits half on the hill.
- Preview all twelve fixture skies with `npx tsx tools/render-contact-sheet.ts`.

This is a rendering asset, not part of the sky model: changing it never changes the fixtures.
