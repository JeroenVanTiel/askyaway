# Sky model

Normative description of the sky model that all three platforms (TypeScript reference, Swift,
Kotlin) implement. It expands spec section 8. The six decisions below were settled by the product
owner on 2026-12-06 (sprint-plan.md, "Sky-model decisions"). They are copied here unchanged. Any
change needs a new owner sign-off.

The TypeScript reference lives in `packages/sky-model`. It generates the `expected` block of
every `/fixtures/sky/*.json` file (schema `sky-fixture.v1`). The native ports must match it within
the fixture tolerances (angles 0.05 degrees, colour channels 1, sunrise/sunset 2 minutes).

## Pipeline

1. Compute sun altitude (with refraction) and azimuth, sunrise and sunset.
2. Compute moon altitude (geocentric) and phase.
3. Pick the three gradient stops and the horizon colour from the altitude (decisions 1 and 3).
4. Apply the weather modifiers in the spec section 8.3 order (decision 2).
5. Convert to sRGB hex (decision 6), build the overlay list and `sun_x` (decision 4).

## Decision 1: horizon colour

One colour per altitude band, taken from the foreground tokens of the owner's visual-direction
notes. It is interpolated like the gradient stops.

| Band           | Horizon   |
|----------------|-----------|
| night          | `#171D36` |
| dusk           | `#282D49` |
| civil_twilight | `#414E68` |
| golden         | `#414E68` |
| day            | `#466B69` |

The weather modifiers that apply to the whole gradient (desaturate, darken) also apply to the
horizon. The snow rule ("lighten bottom stop") does not.

## Decision 2: colour operations

All run in OKLab/OKLCH:

- desaturate 45% multiplies OKLCH chroma by 0.55
- darken 15% multiplies OKLab L by 0.85
- lighten 10% multiplies OKLab L by 1.10, clamped to 1
- modifiers apply in the order they are listed in spec section 8.3 (cloud >= 70 desaturate, then
  rain darken, then snow lighten)

Multiplying chroma at constant hue is the same as multiplying the OKLab `a` and `b` components by
0.55, which is how the reference implements it.

OKLab uses Bjorn Ottosson's matrices (linear sRGB to LMS, cube root, LMS' to Lab). sRGB hex is
decoded with the exact sRGB transfer function (threshold 0.04045).

## Decision 3: band interpolation between edges

Each band's colours are anchored at its upper edge (`max`), with one exception: `day` is anchored
at 20 degrees instead of 90. The anchors are:

| Band           | Anchor (deg) |
|----------------|--------------|
| night          | -18          |
| dusk           | -6           |
| civil_twilight | 0            |
| golden         | 10           |
| day            | 20           |

- Colours are flat below -18 degrees (night) and above 20 degrees (day).
- Between two anchors, colours are interpolated linearly in OKLab, per stop and for the horizon:
  `t = (alt - lower) / (upper - lower)`, `colour = lower + t * (upper - lower)`.

## Decision 4: sun x position

The viewer faces the equator. Azimuth is in degrees clockwise from north.

- lat >= 0: `x = (az - 90) / 180`
- lat < 0: `x = ((az - 270 + 360) mod 360) / 180`
- The result is clamped to 0-1. It is `null` when the sun is not drawn (altitude <= 0).

## Decision 5: sun and moon algorithms

- Sun: NOAA solar position, with the NOAA refraction correction applied to altitude. Sunrise and
  sunset are at -0.833 degrees (zenith 90.833).
- Moon: Meeus low-precision (Astronomical Algorithms, chapter 47, truncated series), geocentric,
  no refraction.
- "Moon above horizon" means moon altitude > 0.
- `moon_phase = ((lambda_moon - lambda_sun) mod 360) / 360` (0 = new, 0.5 = full).

## Decision 6: rounding

OKLab to linear sRGB, then the sRGB transfer function, then clamp each channel to 0-1, then
`round_half_up(v * 255)` (that is `floor(v * 255 + 0.5)`), then uppercase hex. No gamut mapping
beyond the clamp.

## Decision 7: heavy cloud hides the sun and moon (added 2026-12-06)

When `cloud_cover >= 70` (the `clouds_heavy` threshold), neither `sun` nor `moon` is added to the
overlays and `sun_x` is `null`. Colours are unchanged: the gradient still follows sun altitude.
The rule is in spec §8.3 and in both the TypeScript and Swift models.

## Decision 8: moon azimuth and moon_x (added 2026-12-06)

The output adds `moon_azimuth_deg` (degrees clockwise from north, rounded to 4 decimals) and
`moon_x`. `moon_x` maps the moon azimuth exactly like `sun_x` (decision 4, viewer faces the
equator, clamped to 0-1) and is `null` whenever the `moon` overlay is not drawn. Renderers place
the moon at `moon_x` instead of a fixed spot. The sky-fixture.v1 contract and all fixtures carry
both fields. Where the sun and moon sit vertically on the curved hill is a rendering rule, in
`assets/sky/horizon.v1.json` (`body_placement`).

## Decision 9: wind and storm (added 2026-12-11, spec 0.2.5)

Input `wind_gust_kmh` comes from `place_file.now` (hourly has no gusts in v1); missing means calm
(0). Applied after fog, in this order:

- `50 <= wind_gust_kmh < 90` adds `wind`.
- `wind_gust_kmh >= 90` adds `storm` and `clouds_heavy`, and removes `clouds_light` (a storm sky
  has heavy cloud only). Like heavy cloud (decision 7) it hides the sun and the moon, and also the
  stars; `sun_x` and `moon_x` are `null`. Colours are not changed: the gradient still follows sun
  altitude, cloud cover, rain and snow.
- With a thunderstorm (`wmo_code` 95-99) the thunderstorm sky wins: gusts of 50 or more add only
  `wind`, never `storm`, so only its rain slants.

`wind` and `storm` never appear together; they come last in the overlay order. The storm threshold
equals the storm moment (spec §6.3.1). The 50 km/h wind threshold is a proposal awaiting owner
confirmation. Removing `clouds_light`, hiding the stars and leaving colours unchanged are readings
of spec §8.3 made during implementation, also awaiting owner confirmation.

## Implementation notes (no decision changed)

These pin down details the decisions leave open, so all ports behave the same.

- All maths is IEEE double precision. No platform may use single precision.
- Thresholds in spec section 8.3 compare against the unrounded sun altitude (refracted).
- Linear sRGB channels below the transfer-function threshold (0.0031308), including negative
  values, use `12.92 * x`; the later clamp then maps negatives to 0.
- Output angles and `moon_phase` are rounded to 4 decimals so fixtures are stable. Rounding is
  applied after all decisions are evaluated.
- `sunrise_utc` and `sunset_utc` are for the local mean solar day containing `time_utc` (the day
  whose midnight is at longitude/15 hours from UTC midnight). They are ISO 8601 UTC with whole
  seconds, and `null` during polar day or polar night.
- The moon uses UT as the time argument (no delta-T) and the mean obliquity of date.

## Worked example: a modifier (rain darkens the gradient)

Rain applies when `precip_mm >= 0.2` and `snowfall_cm == 0`. It multiplies OKLab L by 0.85.
Take the day top stop `#1B63B8`:

1. Decode to OKLab: L = 0.5044, a = -0.0373, b = -0.1463.
2. Darken: L = 0.5044 x 0.85 = 0.4287; a and b unchanged.
3. Encode: `#004C9F` (the red channel clamps to 0 because the darkened colour is out of gamut).

The same operation turns `#4E9BE0` into `#2D7CBF` and `#B9DDF4` into `#90B3C9`.
With cloud cover >= 70 as well, desaturate runs first: for `#1B63B8` that gives
a = -0.0205, b = -0.0805 (`#446693` on its own), then darken gives `#2F507C`.

## Worked example: an interpolation

Sun altitude 5 degrees lies between civil_twilight (0 degrees) and golden (10 degrees), so
`t = (5 - 0) / (10 - 0) = 0.5`. The top stops are `#51668F` (OKLab 0.5107, -0.0083, -0.0698) and
`#4E7DB8` (OKLab 0.5824, -0.0275, -0.1012). The midpoint in OKLab is (0.5465, -0.0179, -0.0855),
which encodes to `#5071A3`.

The horizon is `#414E68` in both bands, so it stays `#414E68` at 5 degrees.
