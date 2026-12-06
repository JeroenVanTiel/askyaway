// SVG sky renderer. It draws exactly what `computeSky` (packages/sky-model) decided: gradient stops,
// horizon colour, overlay list, sun_x, sun altitude, moon altitude and phase. There is no sky logic
// here; the only numbers computed are screen positions and cosmetic shapes.
//
// Visual direction ("atmospheric minimalism"): no outlines, soft gradients, few simple shapes.
// Layer order: sky, sun/moon, stars, back clouds, front clouds, precipitation, fog, horizon.
// Motion: slow seamless loops (clouds 12-22 s, snow 7-12 s, rain about 1.6 s, sun halo about 6 s),
// transform and opacity only, and none at all when the OS asks for reduced motion.
import type { SkyExpected } from "@meanwhile/sky-model";

/** The part of `computeSky` output the renderer reads. */
export type SkyView = Pick<
  SkyExpected,
  "gradient" | "horizon" | "overlays" | "sun_x" | "sun_altitude_deg" | "moon_altitude_deg" | "moon_phase"
>;

export interface SkyOptions {
  /** Prefix for element ids, so several skies can share one page. */
  id?: string;
  /** Accessible name. Without it the sky is decorative and hidden from assistive technology. */
  label?: string;
}

const W = 400;
const H = 600;
const HORIZON_Y = 520;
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

/** Cloud tints follow how bright the sky is, so clouds do not glow white at night. */
function cloudTints(sunAltitude: number, heavy: boolean): { back: string; front: string } {
  if (sunAltitude > 0) return heavy ? { back: "#DCE2EB", front: "#B7C0CD" } : { back: "#FFFFFF", front: "#F4F7FB" };
  if (sunAltitude > -12) return heavy ? { back: "#A3ABBF", front: "#848DA3" } : { back: "#CBD0DE", front: "#B4BBCD" };
  return heavy ? { back: "#69728A", front: "#556079" } : { back: "#8892AB", front: "#737E98" };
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
}
@keyframes mw-breathe{from{transform:scale(1);opacity:.75}to{transform:scale(1.08);opacity:1}}
@keyframes mw-drift{from{transform:translateX(calc(var(--dx,24px) * -1))}to{transform:translateX(var(--dx,24px))}}
@keyframes mw-twinkle{from{opacity:.55}to{opacity:1}}
@keyframes mw-fall{from{transform:translateY(0)}to{transform:translateY(var(--tile,120px))}}
`.replace(/\n/g, "");

function stars(rand: () => number, id: string): string {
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

function cloudLayer(rand: () => number, id: string, kind: "clouds_light" | "clouds_heavy", depth: "back" | "front", sunAlt: number): string {
  const heavy = kind === "clouds_heavy";
  const count = heavy ? (depth === "back" ? 4 : 3) : depth === "back" ? 2 : 1;
  const grad = `url(#${id}-cloud-${depth})`;
  const base = heavy ? (depth === "back" ? 0.55 : 0.7) : depth === "back" ? 0.38 : 0.45;
  const clouds: string[] = [];
  for (let i = 0; i < count; i++) {
    const w = (heavy ? 150 : 100) + rand() * 70 + (depth === "front" ? 30 : 0);
    const cx = ((i + 0.5) / count) * W + (rand() - 0.5) * 60;
    const cy = 90 + rand() * (heavy ? 240 : 190) + (depth === "front" ? 40 : 0);
    const dur = 12 + Math.round(rand() * 10); // 12-22 s
    const dx = 14 + Math.round(rand() * 22);
    const puffs = [
      [0, 0, 1, 0.34],
      [-0.42, 0.06, 0.62, 0.3],
      [0.4, 0.05, 0.66, 0.3],
      [0.1, -0.12, 0.55, 0.28],
    ]
      .map(([ox, oy, sw, sh]) => `<ellipse cx="${n(cx + w * ox!)}" cy="${n(cy + w * oy!)}" rx="${n(w * sw! * 0.5)}" ry="${n(w * sh! * 0.5)}"/>`)
      .join("");
    clouds.push(`<g class="mw-drift" style="--dur: ${dur}s;--dx: ${dx}px" fill="${grad}" opacity="${n(base)}">${puffs}</g>`);
  }
  return `<g data-layer="clouds-${depth}" data-overlay="${kind}">${clouds.join("")}</g>`;
}

/** A vertical tile of streaks, repeated and slid by exactly one tile height for a seamless loop. */
function fallingTile(rand: () => number, id: string, name: string, opts: { count: number; tile: number; dur: number; draw: (x: number, y: number, r: () => number) => string; layer: string; overlay: string }): string {
  const items: string[] = [];
  for (let i = 0; i < opts.count; i++) items.push(opts.draw(rand() * W, rand() * opts.tile, rand));
  const tiles: string[] = [];
  for (let y = -opts.tile; y < HORIZON_Y + opts.tile; y += opts.tile) tiles.push(`<use href="#${id}-${name}" y="${y}"/>`);
  return (
    `<defs><g id="${id}-${name}">${items.join("")}</g></defs>` +
    `<g data-layer="${opts.layer}" data-overlay="${opts.overlay}" class="mw-fall" style="--dur: ${opts.dur}s;--tile: ${opts.tile}px">${tiles.join("")}</g>`
  );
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
  const rand = rng(SEED);
  const has = (o: SkyView["overlays"][number]) => sky.overlays.includes(o);
  const sunAlt = sky.sun_altitude_deg;
  const [top, mid, low] = sky.gradient;
  const parts: string[] = [];

  // Light clouds and heavy clouds get one tint pair per sky.
  const heavy = has("clouds_heavy");
  const tints = cloudTints(sunAlt, heavy);

  parts.push(
    `<defs>` +
      `<linearGradient id="${id}-sky-grad" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="0" y2="${HORIZON_Y}">` +
      `<stop data-stop="0" offset="0" stop-color="${top}"/><stop data-stop="1" offset="0.5" stop-color="${mid}"/>` +
      `<stop data-stop="2" offset="1" stop-color="${low}"/></linearGradient>` +
      `<linearGradient id="${id}-horizon-fade" x1="0" y1="0" x2="0" y2="1">` +
      `<stop offset="0" stop-color="${sky.horizon}" stop-opacity="0"/><stop offset="0.85" stop-color="${sky.horizon}" stop-opacity="1"/></linearGradient>` +
      `<radialGradient id="${id}-sun-glow"><stop offset="0" stop-color="#FFF1B8" stop-opacity="0.6"/><stop offset="1" stop-color="#FFF1B8" stop-opacity="0"/></radialGradient>` +
      `<radialGradient id="${id}-moon-glow"><stop offset="0" stop-color="#F2F0E4" stop-opacity="0.28"/><stop offset="1" stop-color="#F2F0E4" stop-opacity="0"/></radialGradient>` +
      `<radialGradient id="${id}-cloud-back"><stop offset="0" stop-color="${tints.back}" stop-opacity="1"/><stop offset="1" stop-color="${tints.back}" stop-opacity="0"/></radialGradient>` +
      `<radialGradient id="${id}-cloud-front"><stop offset="0" stop-color="${tints.front}" stop-opacity="1"/><stop offset="1" stop-color="${tints.front}" stop-opacity="0"/></radialGradient>` +
      `<linearGradient id="${id}-fog-grad" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${tints.back}" stop-opacity="0"/><stop offset="0.5" stop-color="${tints.back}" stop-opacity="0.7"/><stop offset="1" stop-color="${tints.back}" stop-opacity="0"/></linearGradient>` +
      `</defs>`,
  );

  parts.push(`<g data-layer="sky"><rect width="${W}" height="${H}" fill="url(#${id}-sky-grad)"/></g>`);

  if (has("sun") && sky.sun_x !== null) {
    const x = 40 + sky.sun_x * (W - 80);
    const y = HORIZON_Y - 36 - (Math.max(sunAlt, 0) / 90) * (HORIZON_Y - 190);
    parts.push(
      `<g data-layer="sun" data-overlay="sun" data-x="${n4(sky.sun_x)}" data-y="${n(y)}">` +
        `<circle class="mw-breathe" style="--dur: 6s" cx="${n(x)}" cy="${n(y)}" r="96" fill="url(#${id}-sun-glow)"/>` +
        `<circle class="mw-sun-core" cx="${n(x)}" cy="${n(y)}" r="22"/></g>`,
    );
  }

  if (has("moon")) {
    // computeSky has no moon azimuth, so the moon sits at a fixed horizontal position.
    const cx = 292;
    const cy = HORIZON_Y - 50 - (Math.max(sky.moon_altitude_deg, 0) / 90) * (HORIZON_Y - 210);
    parts.push(
      `<g data-layer="moon" data-overlay="moon" data-phase="${n4(sky.moon_phase)}">` +
        `<circle class="mw-breathe" style="--dur: 8s" cx="${cx}" cy="${n(cy)}" r="64" fill="url(#${id}-moon-glow)"/>` +
        `<circle class="mw-moon-dim" cx="${cx}" cy="${n(cy)}" r="18"/>` +
        `<path class="mw-moon-lit" data-moon-lit d="${moonPath(cx, cy, 18, sky.moon_phase)}"/></g>`,
    );
  }

  if (has("stars")) parts.push(stars(rand, id));

  for (const kind of ["clouds_light", "clouds_heavy"] as const) {
    if (has(kind)) {
      parts.push(cloudLayer(rand, id, kind, "back", sunAlt));
      parts.push(cloudLayer(rand, id, kind, "front", sunAlt));
    }
  }

  if (has("rain")) {
    parts.push(
      fallingTile(rand, id, "rain", {
        count: 26,
        tile: 120,
        dur: 1.6,
        layer: "rain",
        overlay: "rain",
        draw: (x, y) => `<line x1="${n(x)}" y1="${n(y)}" x2="${n(x - 3)}" y2="${n(y + 16)}" stroke="#DCE6F2" stroke-width="1.2" stroke-linecap="round" opacity="0.5"/>`,
      }),
    );
  }

  if (has("snow")) {
    // Overlay order puts snow after rain; both layers keep the precipitation slot.
    parts.push(
      fallingTile(rand, id, "snow", {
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

  const hy = HORIZON_Y;
  parts.push(
    `<g data-layer="horizon">` +
      `<rect y="${hy - 70}" width="${W}" height="84" fill="url(#${id}-horizon-fade)"/>` +
      `<path data-horizon fill="${sky.horizon}" d="M0 ${hy}C80 ${hy - 18} 160 ${hy - 12} 240 ${hy - 10}S360 ${hy - 14} 400 ${hy - 10}V${H}H0Z"/></g>`,
  );

  const a11y = options.label ? `role="img" aria-label="${esc(options.label)}"` : `aria-hidden="true"`;
  return (
    `<svg data-sky xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${W} ${H}" preserveAspectRatio="xMidYMax slice" ${a11y} ` +
    `style="display:block;inline-size:100%;block-size:100%"><style>${CSS}</style>${parts.join("")}</svg>`
  );
}
