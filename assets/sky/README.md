# Sky assets

`clouds.v1.json` holds the cloud silhouettes and layouts for the `clouds_light` and
`clouds_heavy` overlays. The web, iOS and Android renderers all draw from this one file, so
clouds look the same everywhere. Clouds are never ellipses (owner decision 2026-12-06).

- Paths use only absolute `M`, `L`, `C` and `Z` commands, so they map directly onto SVG,
  SwiftUI `Path` and Android `Path`.
- `layouts` gives each cloud's position and width as a fraction of the sky area; draw them in
  order (back to front).
- `tones` derives the cloud colour from the computed gradient, so clouds follow day and night.
- Preview all twelve fixture skies with `npx tsx tools/render-contact-sheet.ts`.

This is a rendering asset, not part of the sky model: changing it never changes the fixtures.
