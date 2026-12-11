# Sky art v3: the design language of the first mockups

Read from the five screens in `A Sky Away — UI example-png/` (the Everyone cards, the Their day hero, the
A moment card and the widgets). Colours are sampled from the PNGs. Where an earlier v2 rule disagrees with
the mockups, the mockups win.

## Principles

1. **Flat and calm.** Solid fills and a three-stop vertical sky gradient. No outlines, textures or blur.
2. **Everything is a pill or a circle.** Clouds and fog bands are pills. The sun, moon, stars, snow and hail
   are circles. Rain is the only line. The ground is one shallow arc or a flat silhouette.
3. **Recognisable weather.** Rain, snow and hail come in from the top of the card, drawn as in v2: the
   abstract hatching and dot grids of the first v3 draft read too much like a pattern. Stars still sit on a
   staggered grid.
4. **Few, large shapes.** At most three clouds. Clouds may run off the edge of the card.
5. **Quiet at night.** Night clouds are only a little lighter than the sky. The moon is a flat grey disc,
   not a crescent, and may sit partly behind a cloud.
6. **The time owns the top-left.** The sun or moon sits to the right of the time in the upper third.
   Clouds fill the middle. The ground takes the bottom eighth.

## Clouds

A cloud is one of four kinds. Each kind moves as one piece.

| Kind | Where in the mockups | Shape |
|---|---|---|
| Single pill | Opa, left | One pill, height ≈ 0.3 × width, a little see-through (≈ 90 %) |
| Stacked | Opa, right | Base pill (height 0.26 × width). Top pill 0.47 × base width, 1.08 × base height, about 38 % of it above the base, starting 23 % in from the left end |
| Staircase | Mama (card and hero) | Two long pills: the back one bigger, higher and darker; the front one about 0.73 × its size, lower and to the right, overlapping, lighter |
| Band | Daan, Vancouver | A very long, thin, see-through pill. Fog and overcast |

Clouds move in **two lanes** that hug the line between them, so an upper and a lower cloud can sit at
almost the same height. Clouds glide from right to left without stopping and come back in on the right.
All clouds share one average speed, so none ever catches up with another. The lanes still move at
different speeds: they swing in opposite directions, one hurrying while the other lingers, and the swing
never uses more than the room between two clouds. So clouds never overlap, even at the same height.
On mountains and city skylines the lower clouds pass solid in front of the land; the upper clouds stay
behind it, which adds depth.

## Weather marks

- **Rain:** short white streaks (opacity ≈ 0.55), slightly slanted, falling at random from the top of the
  card behind the clouds. Drizzle is sparse and slow, a downpour dense and fast; wind slants it further.
- **Snow:** white flakes of a few sizes, falling from the top and swaying as they go; heavy snow is blown
  sideways. Snow has two light clouds.
- **Hail:** icy pellets with a blue edge that fall fast and bounce once; a few lie on the ground.
- **Storm:** gusts of 90 km/h or more, the same threshold as the storm notification. Dark staircase
  clouds race past and rain is blown almost sideways. No bolt: lightning belongs to the thunderstorm sky.
- **Sun:** pale yellow disc `#FFE7A0` with one soft see-through halo ring.
- **Moon:** flat grey disc `#878788`.
- **Fog:** crisp see-through bands. One crosses the low sun at the horizon, one lies over the land (Daan).

## Sampled colours

| Light | Sky top → horizon | Ground | Cloud |
|---|---|---|---|
| Day (Opa) | `#2069BC` `#4A96DD` `#8BC1EC` | `#2C6A4C` | `#F7FBFE` |
| Dawn (Daan) | `#5B6A90` `#9D8698` `#BE9B9C` | `#3E4A63` | bands `#B2B7C1` |
| Snow dusk (Lena) | `#202855` `#383970` `#635282` | `#171A38` | — |
| Night (Mama) | `#0C1127` `#151D3C` `#222B4E` | `#070A18` | back `#323B5E`, front `#3A4468` |
