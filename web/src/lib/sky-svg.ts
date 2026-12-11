// SVG sky renderer. It draws exactly what `computeSky` (packages/sky-model) decided: gradient stops,
// horizon colour, overlay list, sun_x, moon_x, sun altitude, moon altitude and phase. There is no sky logic
// here; the only numbers computed are screen positions and cosmetic shapes.
//
// Visual direction ("atmospheric minimalism"): no outlines, soft gradients, few simple shapes.
// Layer order: sky, sun/moon, stars, back clouds, front clouds, gusts, precipitation, fog, horizon.
// Motion: slow seamless loops (clouds 12-22 s, snow 7-12 s, rain about 1.6 s, sun halo about 6 s),
// transform and opacity only, and none at all when the OS asks for reduced motion.
// Wind and storm follow the sky v3 rules (docs/design/sky-v3): long thin clouds that move faster,
// rain slanted further (storm: almost sideways), storm clouds dark and racing, gust streaks.
import type { SkyExpected } from "@askyaway/sky-model";
import cloudAsset from "../../../assets/sky/clouds.v1.json";
import hillAsset from "../../../assets/sky/horizon.v1.json";

/** The part of `computeSky` output the renderer reads. */
export type SkyView = Pick<
  SkyExpected,
  "gradient" | "horizon" | "overlays" | "sun_x" | "sun_altitude_deg" | "moon_altitude_deg" | "moon_x" | "moon_phase"
>;

export interface SkyOptions {
  /** Prefix for element ids, so several skies can share one page. */
  id?: string;
  /** Accessible name. Without it the sky is decorative and hidden from assistive technology. */
  label?: string;
  /** "tall" (2:3, default) or "wide" (5:3 card with text over the sky, as in the UI examples). */
  shape?: "tall" | "wide";
  /** Darken the sky where card text sits (TEXT_SCRIM), so white text keeps WCAG AA contrast. */
  scrim?: boolean;
}

/**
 * Text scrim for wide cards: [y as a fraction of card height, black alpha], linear in between.
 * Tuned so white text passes AA on every fixture sky (see sky-svg.test.ts); strongest at the bottom
 * line, which can sit over fog or snow, faint behind the time.
 */
export const TEXT_SCRIM: ReadonlyArray<readonly [number, number]> = [
  [0, 0.22],
  [0.3, 0.22],
  [0.62, 0.2],
  [0.8, 0.55],
  [1, 0.6],
];

/**
 * Where card text sits, as [top, bottom, required contrast] in fractions of the card height. The
 * card CSS (SkyCard.astro) places the text inside these bands; an e2e test checks it.
 */
export const CARD_TEXT_BANDS = {
  name: [0.06, 0.17, 3],
  region: [0.17, 0.28, 4.5],
  time: [0.28, 0.62, 3],
  line: [0.8, 0.95, 4.5],
} as const;

const HILL = hillAsset as { box_w: number; box_h: number; d: string; height: number };

interface Geometry {
  W: number;
  H: number;
  HILL_H: number;
  HILL_TOP: number;
  /** The sky area ends where the hill's sides meet the panel (asset `sky_area`); overlays are placed above it. */
  HORIZON_Y: number;
  /** The renderer's own top line for bodies at 90 degrees. */
  ZENITH_Y: number;
}

function geometry(W: number, H: number, ZENITH_Y: number): Geometry {
  const HILL_H = HILL.height * H;
  const HILL_TOP = H - HILL_H;
  return { W, H, HILL_H, HILL_TOP, HORIZON_Y: HILL_TOP + 0.6 * HILL_H, ZENITH_Y };
}

const TALL = geometry(400, 600, 110);
const WIDE = geometry(600, 360, 60);

/** Hill surface height at panel x fraction, as a fraction of the hill box (cubic solved for x). */
export function hillSurface(xFrac: number): number {
  const v = HILL.d.match(/-?\d+(\.\d+)?/g)!.map(Number) as [number, number, number, number, number, number, number, number];
  const bez = (t: number, a: number, b: number, c: number, d: number) => (1 - t) ** 3 * a + 3 * (1 - t) ** 2 * t * b + 3 * (1 - t) * t ** 2 * c + t ** 3 * d;
  const target = xFrac * HILL.box_w;
  let lo = 0;
  let hi = 1;
  for (let i = 0; i < 50; i++) {
    const mid = (lo + hi) / 2;
    if (bez(mid, v[0], v[2], v[4], v[6]) < target) lo = mid;
    else hi = mid;
  }
  return bez((lo + hi) / 2, v[1], v[3], v[5], v[7]) / HILL.box_h;
}

/** Sun/moon centre y (asset `body_placement`): on the hill surface at 0 degrees, rising to ZENITH_Y at 90. */
export function bodyCentreY(altitudeDeg: number, xFrac: number, g: Geometry = TALL): number {
  const ground = g.HILL_TOP + hillSurface(xFrac) * g.HILL_H;
  return ground - (Math.max(altitudeDeg, 0) / 90) * (ground - g.ZENITH_Y);
}
const SEED = 0x5eed;

/** Small deterministic generator so the same sky always draws the same stars and clouds. */
function rng(seed: number): () => number {
  let s = seed >>> 0;
  return () => {
    s = (s + 0x6d2b79f5) >>> 0;
    let t = s;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const n = (v: number): string => String(Math.round(v * 100) / 100);
const n4 = (v: number): string => String(Math.round(v * 1e4) / 1e4);
const esc = (s: string): string => s.replace(/&/g, "&amp;").replace(/"/g, "&quot;").replace(/</g, "&lt;").replace(/>/g, "&gt;");

// Cloud shapes, layouts and tones are shared with iOS and Android (assets/sky/clouds.v1.json).
interface CloudAsset {
  shapes: Record<string, { box_w: number; box_h: number; d: string }>;
  layouts: Record<"clouds_light" | "clouds_heavy", Array<{ shape: string; x: number; y: number; w: number; tone: string; opacity: number }>>;
  layouts_wide: CloudAsset["layouts"];
  tones: Record<string, { day: number; night: number }>;
}
const CLOUDS = cloudAsset as unknown as CloudAsset;

/** Moving air, decided by the model's `wind` / `storm` overlays. */
type Air = "calm" | "wind" | "storm";

/**
 * Wind and storm, from sky v3 (`clouds.windStretch`, `clouds.windThin`, `rain.windSlant`,
 * `rain.stormSlant`, storm `speed`): cloud stretch and thinning, rain slant as dx per dy, how much
 * faster and further clouds drift, gust streaks, and the dark storm cloud tone.
 */
export const AIR = {
  stretch: 1.7,
  thin: 0.7,
  slant: { calm: 3 / 16, wind: 0.55, storm: 1.1 },
  /** Cloud drift: share of the sky width and loop length factor. */
  drift: { calm: [0.03, 1], wind: [0.08, 0.4], storm: [0.12, 0.25] },
  rainCount: { calm: 26, wind: 26, storm: 40 },
  /** Gust streaks: count, colour, opacity, seconds to cross the sky. */
  gusts: { wind: [3, "#FFFFFF", 0.35, 7], storm: [5, "#C9D1DC", 0.3, 3.5] },
  /** Storm clouds move this far from their usual tone towards the storm grey. */
  stormGrey: "#2A2F3A",
  stormDark: 0.55,
} as const;

/** Mixes two #RRGGBB colours in sRGB: t = 0 gives a, 1 gives b. */
function mixHex(a: string, b: string, t: number): string {
  const ch = (h: string) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16));
  const [x, y] = [ch(a), ch(b)];
  return "#" + x.map((v, i) => Math.round(v + (y[i]! - v) * t).toString(16).padStart(2, "0").toUpperCase()).join("");
}

/** Mixes a #RRGGBB colour towards white by t (0..1) in sRGB, as the asset's `tones` note describes. */
function towardsWhite(hex: string, t: number): string {
  const c = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16));
  return "#" + c.map((v) => Math.round(v + (255 - v) * t).toString(16).padStart(2, "0").toUpperCase()).join("");
}

const CSS = `
.mw-sun-core{fill:#FFF6D6}
.mw-moon-lit{fill:#F4F1E6}
.mw-moon-dim{fill:#F2F0E4;opacity:.14}
@media (prefers-reduced-motion: no-preference){
.mw-breathe{transform-box:fill-box;transform-origin:center;animation:mw-breathe var(--dur,6s) ease-in-out infinite alternate}
.mw-drift{animation:mw-drift var(--dur,16s) ease-in-out infinite alternate}
.mw-twinkle{animation:mw-twinkle var(--dur,9s) ease-in-out infinite alternate}
.mw-fall{animation:mw-fall var(--dur,1.6s) linear infinite}
.mw-fog{animation:mw-drift var(--dur,20s) ease-in-out infinite alternate}
.mw-gust{animation:mw-gust var(--dur,7s) linear infinite}
}
@keyframes mw-breathe{from{transform:scale(1);opacity:.75}to{transform:scale(1.08);opacity:1}}
@keyframes mw-drift{from{transform:translateX(calc(var(--dx,24px) * -1))}to{transform:translateX(var(--dx,24px))}}
@keyframes mw-twinkle{from{opacity:.55}to{opacity:1}}
@keyframes mw-fall{from{transform:translate(0,0)}to{transform:translate(var(--sx,0px),var(--tile,120px))}}
@keyframes mw-gust{from{transform:translateX(0)}to{transform:translateX(var(--gx,-600px))}}
`.replace(/\n/g, "");

function stars(rand: () => number, id: string, { W, HORIZON_Y }: Geometry): string {
  const groups = [0, 1].map((g) => {
    const dots: string[] = [];
    for (let i = 0; i < 34; i++) {
      const r = 0.6 + rand() * 1.1;
      dots.push(`<circle cx="${n(rand() * W)}" cy="${n(rand() * (HORIZON_Y - 90))}" r="${n(r)}" fill="#FFFFFF" opacity="${n(0.45 + rand() * 0.5)}"/>`);
    }
    return `<g class="mw-twinkle" style="--dur: ${g === 0 ? 7 : 11}s;animation-delay:${g * -3}s">${dots.join("")}</g>`;
  });
  return `<g data-layer="stars" data-overlay="stars" id="${id}-stars">${groups.join("")}</g>`;
}

function cloudLayer(kind: "clouds_light" | "clouds_heavy", depth: "back" | "front", gradientMid: string, sunAlt: number, g: Geometry, air: Air): string {
  const { W, HORIZON_Y } = g;
  // The asset lists clouds back to front: the first half is drawn in the back layer, the rest in
  // the front layer.
  const layout = (g === WIDE ? CLOUDS.layouts_wide : CLOUDS.layouts)[kind];
  const split = Math.ceil(layout.length / 2);
  const [from, to] = depth === "back" ? [0, split] : [split, layout.length];
  const paths: string[] = [];
  for (let i = from!; i < to!; i++) {
    const item = layout[i]!;
    const shape = CLOUDS.shapes[item.shape]!;
    const tone = CLOUDS.tones[item.tone]!;
    const scale = (item.w * W) / shape.box_w;
    let fill = towardsWhite(gradientMid, sunAlt > 0 ? tone.day : tone.night);
    if (air === "storm") fill = mixHex(fill, AIR.stormGrey, AIR.stormDark);
    // Wind clouds are long and thin: stretched around their own centre, so they stay in their place.
    const [sx, sy] = air === "calm" ? [scale, scale] : [scale * AIR.stretch, scale * AIR.thin];
    const x = item.x * W - (item.w * W * (sx / scale - 1)) / 2;
    // Drift (asset `motion`): up to 3% of the sky width, 16-22 s, alternating direction, back slower.
    // Wind and storm drift further and faster.
    const [share, pace] = AIR.drift[air];
    const dur = (depth === "back" ? 20 + (i % 2) * 2 : 16 + (i % 2) * 2) * pace;
    const reverse = i % 2 === 1 ? ";animation-direction:alternate-reverse" : "";
    paths.push(
      `<g class="mw-drift" style="--dur: ${n(dur)}s;--dx: ${n(share * W)}px${reverse}">` +
        `<path transform="translate(${n(x)} ${n(item.y * HORIZON_Y)}) scale(${n4(sx)}${sx === sy ? "" : ` ${n4(sy)}`})" d="${shape.d}" fill="${fill}" opacity="${item.opacity}"/></g>`,
    );
  }
  return `<g data-layer="clouds-${depth}" data-overlay="${kind}">${paths.join("")}</g>`;
}


/**
 * A vertical tile of streaks, repeated and slid by exactly one tile height for a seamless loop.
 * With `slant` (dx per dy) the rows shift sideways too: each row sits where the row above it ends
 * up after one loop, and is drawn three times side by side so the whole width stays covered.
 */
function fallingTile(rand: () => number, id: string, name: string, { W, HORIZON_Y }: Geometry, opts: { count: number; tile: number; dur: number; draw: (x: number, y: number, r: () => number) => string; layer: string; overlay: string; slant?: number }): string {
  const items: string[] = [];
  for (let i = 0; i < opts.count; i++) items.push(opts.draw(rand() * W, rand() * opts.tile, rand));
  const tiles: string[] = [];
  const slant = opts.slant ?? 0;
  for (let y = -opts.tile; y < HORIZON_Y + opts.tile; y += opts.tile) {
    if (slant === 0) tiles.push(`<use href="#${id}-${name}" y="${y}"/>`);
    else {
      const ox = (((-slant * y) % W) + W) % W;
      for (const x of [ox - W, ox, ox + W]) tiles.push(`<use href="#${id}-${name}" x="${n(x)}" y="${y}"/>`);
    }
  }
  const sx = slant === 0 ? "" : `;--sx: ${n(-slant * opts.tile)}px`;
  return (
    `<defs><g id="${id}-${name}">${items.join("")}</g></defs>` +
    `<g data-layer="${opts.layer}" data-overlay="${opts.overlay}" class="mw-fall" style="--dur: ${opts.dur}s;--tile: ${opts.tile}px${sx}">${tiles.join("")}</g>`
  );
}

/** Thin streaks of air gliding right to left across the sky; drawn twice, one sky width apart, for a seamless loop. */
function gusts(rand: () => number, air: "wind" | "storm", { W, HORIZON_Y }: Geometry): string {
  const [count, colour, opacity, dur] = AIR.gusts[air];
  const pills: string[] = [];
  for (let i = 0; i < count; i++) {
    const w = W * (0.22 + rand() * 0.16);
    const y = HORIZON_Y * (0.18 + (0.6 * (i + rand() * 0.6)) / count);
    const x = rand() * W;
    for (const ox of [0, W]) pills.push(`<rect x="${n(x + ox)}" y="${n(y)}" width="${n(w)}" height="3" rx="1.5" fill="${colour}" opacity="${opacity}"/>`);
  }
  return `<g data-layer="gusts" data-overlay="${air}"><g class="mw-gust" style="--dur: ${dur}s;--gx: ${-W}px">${pills.join("")}</g></g>`;
}

function moonPath(cx: number, cy: number, r: number, phase: number): string {
  // phase 0 = new, 0.5 = full. The terminator is half an ellipse whose width follows cos(2 pi phase).
  const c = Math.cos(2 * Math.PI * phase);
  const rx = r * Math.abs(c);
  const waxing = phase < 0.5;
  const outer = waxing ? 1 : 0;
  const inner = waxing ? (c > 0 ? 0 : 1) : c < 0 ? 0 : 1;
  return `M${n(cx)} ${n(cy - r)}A${r} ${r} 0 0 ${outer} ${n(cx)} ${n(cy + r)}A${n(rx)} ${r} 0 0 ${inner} ${n(cx)} ${n(cy - r)}Z`;
}

export function renderSkySvg(sky: SkyView, options: SkyOptions = {}): string {
  const id = options.id ?? "sky";
  const g = options.shape === "wide" ? WIDE : TALL;
  const { W, H, HILL_H, HILL_TOP, HORIZON_Y } = g;
  const rand = rng(SEED);
  const has = (o: SkyView["overlays"][number]) => sky.overlays.includes(o);
  const sunAlt = sky.sun_altitude_deg;
  const air: Air = has("storm") ? "storm" : has("wind") ? "wind" : "calm";
  const [top, mid, low] = sky.gradient;
  const parts: string[] = [];

  // Fog uses the same tone family as the clouds so it follows day and night.
  const fogTone = CLOUDS.tones["bright"]!;
  const fogTint = towardsWhite(mid!, sunAlt > 0 ? fogTone.day : fogTone.night);

  parts.push(
    `<defs>` +
      `<linearGradient id="${id}-sky-grad" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="0" y2="${HORIZON_Y}">` +
      `<stop data-stop="0" offset="0" stop-color="${top}"/><stop data-stop="1" offset="0.5" stop-color="${mid}"/>` +
      `<stop data-stop="2" offset="1" stop-color="${low}"/></linearGradient>` +
      `<radialGradient id="${id}-sun-glow"><stop offset="0" stop-color="#FFF1B8" stop-opacity="0.6"/><stop offset="1" stop-color="#FFF1B8" stop-opacity="0"/></radialGradient>` +
      `<radialGradient id="${id}-moon-glow"><stop offset="0" stop-color="#F2F0E4" stop-opacity="0.28"/><stop offset="1" stop-color="#F2F0E4" stop-opacity="0"/></radialGradient>` +
      `<linearGradient id="${id}-fog-grad" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${fogTint}" stop-opacity="0"/><stop offset="0.5" stop-color="${fogTint}" stop-opacity="0.7"/><stop offset="1" stop-color="${fogTint}" stop-opacity="0"/></linearGradient>` +
      `</defs>`,
  );

  parts.push(`<g data-layer="sky"><rect width="${W}" height="${H}" fill="url(#${id}-sky-grad)"/></g>`);

  if (has("sun") && sky.sun_x !== null) {
    const x = 40 + sky.sun_x * (W - 80);
    const y = bodyCentreY(sunAlt, x / W, g);
    parts.push(
      `<g data-layer="sun" data-overlay="sun" data-x="${n4(sky.sun_x)}" data-y="${n(y)}">` +
        `<circle class="mw-breathe" style="--dur: 6s" cx="${n(x)}" cy="${n(y)}" r="96" fill="url(#${id}-sun-glow)"/>` +
        `<circle class="mw-sun-core" cx="${n(x)}" cy="${n(y)}" r="22"/></g>`,
    );
  }

  if (has("moon") && sky.moon_x !== null) {
    const cx = 40 + sky.moon_x * (W - 80);
    const cy = bodyCentreY(sky.moon_altitude_deg, cx / W, g);
    parts.push(
      `<g data-layer="moon" data-overlay="moon" data-phase="${n4(sky.moon_phase)}" data-x="${n4(sky.moon_x)}" data-y="${n(cy)}">` +
        `<circle class="mw-breathe" style="--dur: 8s" cx="${n(cx)}" cy="${n(cy)}" r="64" fill="url(#${id}-moon-glow)"/>` +
        `<circle class="mw-moon-dim" cx="${n(cx)}" cy="${n(cy)}" r="18"/>` +
        `<path class="mw-moon-lit" data-moon-lit d="${moonPath(cx, cy, 18, sky.moon_phase)}"/></g>`,
    );
  }


  if (has("stars")) parts.push(stars(rand, id, g));

  for (const kind of ["clouds_light", "clouds_heavy"] as const) {
    if (has(kind)) {
      parts.push(cloudLayer(kind, "back", mid!, sunAlt, g, air));
      parts.push(cloudLayer(kind, "front", mid!, sunAlt, g, air));
    }
  }

  if (air !== "calm") parts.push(gusts(rand, air, g));

  if (has("rain")) {
    parts.push(
      fallingTile(rand, id, "rain", g, {
        count: AIR.rainCount[air],
        tile: 120,
        dur: 1.6,
        layer: "rain",
        overlay: "rain",
        // Calm rain keeps its streak slant and falls straight; wind and storm rain falls along its slant.
        slant: air === "calm" ? 0 : AIR.slant[air],
        draw: (x, y) => `<line x1="${n(x)}" y1="${n(y)}" x2="${n(x - AIR.slant[air] * 16)}" y2="${n(y + 16)}" stroke="#DCE6F2" stroke-width="1.2" stroke-linecap="round" opacity="0.5"/>`,
      }),
    );
  }

  if (has("snow")) {
    // Overlay order puts snow after rain; both layers keep the precipitation slot.
    parts.push(
      fallingTile(rand, id, "snow", g, {
        count: 30,
        tile: 160,
        dur: 9,
        layer: "snow",
        overlay: "snow",
        draw: (x, y, r) => `<circle cx="${n(x)}" cy="${n(y)}" r="${n(1 + r() * 1.8)}" fill="#FFFFFF" opacity="${n(0.6 + r() * 0.35)}"/>`,
      }),
    );
  }

  if (has("fog")) {
    parts.push(
      `<g data-layer="fog" data-overlay="fog">` +
        `<g class="mw-fog" style="--dur: 20s;--dx: 30px"><rect x="-60" y="${HORIZON_Y - 150}" width="${W + 120}" height="190" fill="url(#${id}-fog-grad)" opacity="0.8"/></g>` +
        `<g class="mw-fog" style="--dur: 16s;--dx: 22px"><rect x="-60" y="${HORIZON_Y - 70}" width="${W + 120}" height="120" fill="url(#${id}-fog-grad)" opacity="0.7"/></g></g>`,
    );
  }

  // Curved hill (assets/sky/horizon.v1.json), stretched to the panel width, bottom on the panel edge.
  parts.push(
    `<g data-layer="horizon"><path data-horizon transform="translate(0 ${n(HILL_TOP)}) scale(${n4(W / HILL.box_w)} ${n4(HILL_H / HILL.box_h)})" d="${HILL.d}" fill="${sky.horizon}"/></g>`,
  );

  if (options.scrim) {
    const stops = TEXT_SCRIM.map(([y, a]) => `<stop offset="${y}" stop-color="#000000" stop-opacity="${a}"/>`).join("");
    parts.push(
      `<defs><linearGradient id="${id}-scrim" x1="0" y1="0" x2="0" y2="1">${stops}</linearGradient></defs>` +
        `<g data-layer="scrim"><rect width="${W}" height="${H}" fill="url(#${id}-scrim)"/></g>`,
    );
  }

  const a11y = options.label ? `role="img" aria-label="${esc(options.label)}"` : `aria-hidden="true"`;
  return (
    `<svg data-sky xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${W} ${H}" preserveAspectRatio="xMidYMax slice" ${a11y} ` +
    `style="display:block;inline-size:100%;block-size:100%"><style>${CSS}</style>${parts.join("")}</svg>`
  );
}
