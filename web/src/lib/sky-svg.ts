// SVG sky renderer, sky art v3 (docs/design/sky-v3, approved 2026-12-11). It draws what `computeSky`
// (packages/sky-model) decided: gradient, ground colour (`horizon`), weather type, light, cloud colours,
// sun and moon. Shapes and motion come from assets/sky/sky.v3.json, shared with iOS; this file only
// places them. Port of docs/design/sky-v3/sky.js with the card's own size and the real sun and moon.
//
// Layer order: sky, stars, moon, sun, fog-back, precipitation, clouds, flash, ground, clouds-front,
// fog-front, ground-detail, bolt, scrim. Motion is SMIL; `settleSky` holds the still frame (the
// one widgets show) when the reader asks for reduced motion.
import type { SkyExpected } from "@askyaway/sky-model";
import asset from "../../../assets/sky/sky.v3.json";

/** The part of `computeSky` output the renderer reads. */
export type SkyView = Pick<
  SkyExpected,
  | "gradient" | "horizon" | "overlays" | "weather" | "light" | "cloud" | "cloud_grey" | "fog"
  | "sun_x" | "sun_altitude_deg" | "moon_altitude_deg" | "moon_x" | "moon_phase"
>;

/** Landscape under the sky (city-index.v1 column 9, place file `city.land`). */
export type Land = "hills" | "mountains" | "coast" | "dunes" | "city";

export interface SkyOptions {
  /** Prefix for element ids, so several skies can share one page. */
  id?: string;
  /** Accessible name. Without it the sky is decorative and hidden from assistive technology. */
  label?: string;
  /** "tall" (2:3, default) or "wide" (5:3 card with text over the sky, as in the UI examples). */
  shape?: "tall" | "wide";
  /**
   * Darken the sky where text sits, so white text keeps WCAG AA contrast: true for the share card
   * (TEXT_SCRIM, text top to bottom), "top" for cards with text only along the top (TEXT_SCRIM_TOP),
   * which leaves the horizon, a low sun and the land at full colour.
   */
  scrim?: boolean | "top";
  /** Default hills. */
  land?: Land;
  /** Seed for star, cloud and rain placement; the same seed always draws the same sky. */
  seed?: number;
}

/**
 * Text scrim for wide cards: [y as a fraction of card height, black alpha], linear in between.
 * Tuned so white text passes AA on every fixture sky (see sky-svg.test.ts); strongest at the bottom
 * line, which can sit over fog or snow, faint behind the time.
 */
export const TEXT_SCRIM: ReadonlyArray<readonly [number, number]> = [
  [0, 0.24],
  [0.3, 0.24],
  [0.62, 0.2],
  [0.8, 0.55],
  [1, 0.6],
];

/**
 * Text scrim for cards with text only in the top 45% (the app's main panel: time, temperature): the
 * same shade as TEXT_SCRIM down to 0.45, then fading out, so the horizon, a low sun and the land keep
 * their colour.
 */
export const TEXT_SCRIM_TOP: ReadonlyArray<readonly [number, number]> = [
  [0, 0.24],
  [0.3, 0.24],
  [0.45, 0.22],
  [0.65, 0],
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

type Kind = "single" | "stacked" | "stair" | "band";
interface WeatherShape {
  up?: Kind[];
  low?: Kind[];
  size?: number;
  speed?: number;
  rain?: [number, number, number];
  snow?: [number, number];
  flake?: number;
  snow_wind?: boolean;
  hail?: boolean;
  flash?: boolean;
  glaze?: boolean;
  wind?: boolean;
  storm?: boolean;
  heat?: boolean;
  fog?: number;
  hide_bodies?: boolean;
}
const V3 = asset as unknown as {
  design: { w: number; size: number; still_s: number };
  weather: Record<SkyView["weather"], WeatherShape>;
  clouds: Record<string, number>;
  lanes: Record<string, number>;
  bodies: { sun: Record<string, string>; moon: string } & Record<string, number>;
  rain: Record<string, number>;
  snow: Record<string, number>;
  fog: Record<string, number>;
  thunder: { bolt: string; flash_colour: string; path: string; bolt_scale: number; flash: number };
  hail: { count: number; size: number; resting: number; colour: string; edge: string };
  heat: Record<string, number>;
  glaze: string;
  ground: {
    arc: [number, number];
    far_mix: number;
    sea: { day: string; night: string; mix: number };
    sand: { day: string; night: string; mix: number; far_mix: number };
    city: { day: string; night: string; mix: number; desat: number; base: number; lights: number; light: string; blocks: Array<[number, number, number, string?]> };
  };
};

/** Card width and the size unit (the design height) in design units. */
export const W = V3.design.w;
const S = V3.design.size;
/** Seconds into the loop that widgets and reduced motion show. */
export const STILL = V3.design.still_s;
const HEIGHTS = { wide: 168, tall: 420 } as const;

const hex = (h: string) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16)) as [number, number, number];
const toHex = (c: number[]) => "#" + c.map((v) => Math.max(0, Math.min(255, Math.round(v))).toString(16).padStart(2, "0")).join("").toUpperCase();
const mix = (a: string, b: string, t: number) => {
  const [x, y] = [hex(a), hex(b)];
  return toHex(x.map((v, i) => v + (y[i]! - v) * t));
};
const desat = (c: string, t: number) => {
  const [r, g, b] = hex(c);
  const l = 0.3 * r + 0.59 * g + 0.11 * b;
  return toHex([r, g, b].map((v) => v + (l - v) * t));
};
const f = (v: number) => v.toFixed(1);
const esc = (s: string): string => s.replace(/&/g, "&amp;").replace(/"/g, "&quot;").replace(/</g, "&lt;").replace(/>/g, "&gt;");

/** Seeded generator of sky.js (mulberry32), so web and iOS place everything the same way. */
export function rng(seed: number): () => number {
  let s = seed | 0;
  return () => {
    s = (s + 0x6d2b79f5) | 0;
    let t = Math.imul(s ^ (s >>> 15), 1 | s);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const pill = (x: number, y: number, w: number, h: number, fill: string, op = 1) =>
  `<rect x="${f(x)}" y="${f(y)}" width="${f(w)}" height="${f(h)}" rx="${f(h / 2)}" fill="${fill}"${op < 1 ? ` fill-opacity="${op}"` : ""}/>`;

/** Card geometry: v3 shares of the design height map onto the bottom `D` of a card `H` high. */
interface Geo {
  H: number;
  D: number;
  /** y of a share of the design height. */
  Y: (share: number) => number;
}
function geo(H: number): Geo {
  const D = Math.min(H, 1.5 * S);
  return { H, D, Y: (share) => H - (1 - share) * D };
}

/** The ground arc (hills): y at x. */
function arcY(g: Geo, x: number): number {
  const [e, m] = V3.ground.arc;
  const t = x / W;
  return g.Y((1 - t) ** 2 * e + 2 * t * (1 - t) * m + t * t * e);
}

interface Shape {
  w: number;
  h: number;
  draw: (x: number, y: number) => string;
}

/** One cloud of a given kind: its shape (drawn with x, y = top-left of the bounding box) and its size. */
function cloudShape(kind: Kind, k: number, c: string, w: WeatherShape, grey: string): Shape {
  const C = V3.clouds as Record<string, number>;
  const N = (key: string) => C[key]!;
  if (kind === "band") {
    const h = S * N("band_h") * k, bw = W * N("band_width") * Math.min(k, 1.25);
    return { w: bw, h, draw: (x, y) => pill(x, y, bw, h, c, N("band_opacity")) };
  }
  if (kind === "single") {
    let h = S * N("single_h") * k, bw = h / N("single_ratio");
    if (w.wind) { bw *= N("wind_stretch"); h *= N("wind_thin"); }
    return { w: bw, h, draw: (x, y) => pill(x, y, bw, h, c, N("single_opacity")) };
  }
  if (kind === "stacked") {
    // In wind the base stretches and thins like a single pill; the top pill keeps its usual length.
    let h = S * N("base_h") * k, bw = h / N("base_ratio");
    const tw = bw * N("top_width");
    if (w.wind) { bw *= N("wind_stretch"); h *= N("wind_thin"); }
    const th = h * N("top_height"), rise = th * N("top_rise");
    return { w: bw, h: h + rise, draw: (x, y) => pill(x + bw * N("top_inset"), y, tw, th, c, N("pill_opacity")) + pill(x, y + rise, bw, h, c, N("pill_opacity")) };
  }
  // Staircase: a bigger, darker back pill and a smaller, lighter front pill lower and to the right.
  const hb = S * N("stair_h") * k, wb = hb / N("stair_ratio"), hf = hb * N("front_scale"), wf = wb * N("front_scale");
  const fx = wb * N("front_x"), fy = hb * N("front_y"), back = mix(c, grey, N("back_shade"));
  return { w: Math.max(wb, fx + wf), h: fy + hf, draw: (x, y) => pill(x, y, wb, hb, back) + pill(x + fx, y + fy, wf, hf, c) };
}

/** Rain streaks, swaying flakes and bouncing hail, all falling from the top of the card. */
function precipitation(w: WeatherShape, r: () => number, land: Land, g: Geo, windy: boolean): string {
  const R = V3.rain, Sn = V3.snow, Hl = V3.hail, H = g.H, out: string[] = [];
  const more = (count: number) => Math.round((count * H) / S); // the same density on taller cards
  if (w.rain) {
    const [count, len, secs] = w.rain;
    // Decision 9: a thunderstorm with gusts keeps its own sky, only its rain slants.
    const slant = w.storm ? R["storm_slant"]! : w.wind || windy ? R["wind_slant"]! : R["slant"]!;
    // Storm rain blows far to the left while it falls, so it starts over a wider strip to fill the card.
    const reach = W + 60 + (w.storm ? slant * H : 0);
    for (let i = 0; i < more(count); i++) {
      const x = r() * reach - 10, y = r() * H;
      out.push(`<line x1="${f(x)}" y1="${f(y - H)}" x2="${f(x - slant * len)}" y2="${f(y - H + len)}" stroke="#FFFFFF" stroke-width="${R["width"]}" stroke-linecap="round" opacity="${R["opacity"]}">`
        + `<animateTransform attributeName="transform" type="translate" values="0 0;${f(-slant * H)} ${f(H)}" dur="${secs}s" begin="-${(r() * secs).toFixed(2)}s" repeatCount="indefinite"/></line>`);
    }
  }
  if (w.snow) {
    const [count, secs] = w.snow, blow = w.snow_wind ? Sn["blow"]! * H : 0;
    for (let i = 0; i < more(count); i++) {
      const x = r() * (W + 40 + blow), y = r() * H, sway = 6 + r() * 6;
      out.push(`<circle cx="${f(x)}" cy="${f(y - H)}" r="${((w.flake ?? 0.9) + r() * 1.2).toFixed(2)}" fill="#FFFFFF" opacity="${Sn["opacity"]}">`
        + `<animateTransform attributeName="transform" type="translate" values="0 0;${f(sway - blow / 2)} ${f(H / 2)};${f(-blow)} ${f(H)}" dur="${secs}s" begin="-${(r() * secs).toFixed(2)}s" repeatCount="indefinite"/></circle>`);
    }
  }
  if (w.hail) {
    for (let i = 0; i < more(Hl.count); i++) {
      const x = r() * W, rr = Hl.size + r() * 1.2, secs = 0.7 + r() * 0.3;
      out.push(`<circle cx="${f(x)}" cy="0" r="${rr.toFixed(2)}" fill="${Hl.colour}" stroke="${Hl.edge}" stroke-width="0.8">`
        // On the coast the pellets drop into the sea (drawn over them) at the same speed instead of bouncing on it.
        + (land === "coast"
          ? `<animate attributeName="cy" values="0;${f(H)};${f(H)}" keyTimes="0;0.81;1" dur="${secs.toFixed(2)}s" begin="-${(r() * secs).toFixed(2)}s" repeatCount="indefinite"/></circle>`
          : `<animate attributeName="cy" values="0;${f(g.Y(0.86))};${f(g.Y(0.8))};${f(g.Y(0.86))}" keyTimes="0;0.7;0.85;1" dur="${secs.toFixed(2)}s" begin="-${(r() * secs).toFixed(2)}s" repeatCount="indefinite"/></circle>`));
    }
  }
  return out.join("");
}

/** Ground shapes: flat silhouettes. Hills is one shallow arc; at dawn and golden hour a lighter far ridge adds depth. */
function ground(land: Land, gc: string, far: string, light: SkyView["light"], r: () => number, g: Geo): string {
  const night = light === "night", layered = light === "twilight" || light === "golden";
  const { Y, H } = g, G = V3.ground;
  const P = (pts: Array<[number, number]>) => pts.map(([x, y], i) => `${i ? "L" : "M"} ${f(W * x)} ${f(Y(y))}`).join(" ") + ` L ${W} ${f(H)} L 0 ${f(H)} Z`;
  switch (land) {
    case "mountains":
      return `<path d="${P([[0, 0.8], [0.18, 0.56], [0.3, 0.68], [0.46, 0.5], [0.64, 0.72], [0.8, 0.58], [1, 0.74]])}" fill="${far}" stroke="${far}" stroke-width="6" stroke-linejoin="round"/>`
        + `<path d="${P([[0, 0.9], [0.24, 0.76], [0.42, 0.85], [0.64, 0.74], [0.88, 0.87], [1, 0.84]])}" fill="${gc}" stroke="${gc}" stroke-width="6" stroke-linejoin="round"/>`;
    case "coast": {
      const sea = mix(far, night ? G.sea.night : G.sea.day, G.sea.mix);
      return `<path d="M ${f(W * 0.6)} ${f(Y(0.84))} Q ${f(W * 0.8)} ${f(Y(0.68))} ${W} ${f(Y(0.74))} L ${W} ${f(Y(0.86))} Z" fill="${far}"/>`
        + `<rect y="${f(Y(0.84))}" width="${W}" height="${f(H - Y(0.84))}" fill="${sea}"/>`
        + pill(W * 0.12, Y(0.88), W * 0.16, 2, "#FFFFFF", night ? 0.25 : 0.45) + pill(W * 0.5, Y(0.93), W * 0.22, 2, "#FFFFFF", night ? 0.2 : 0.35)
        + `<path d="M 0 ${f(Y(0.9))} Q ${f(W * 0.2)} ${f(Y(0.84))} ${f(W * 0.36)} ${f(H)} L 0 ${f(H)} Z" fill="${gc}"/>`;
    }
    case "dunes": {
      const sand = mix(gc, night ? G.sand.night : G.sand.day, G.sand.mix), sandFar = mix(sand, far, G.sand.far_mix);
      return `<path d="M 0 ${f(Y(0.84))} Q ${f(W * 0.3)} ${f(Y(0.7))} ${f(W * 0.62)} ${f(Y(0.84))} Q ${f(W * 0.82)} ${f(Y(0.74))} ${W} ${f(Y(0.8))} L ${W} ${f(H)} L 0 ${f(H)} Z" fill="${sandFar}"/>`
        + `<path d="M 0 ${f(Y(0.95))} Q ${f(W * 0.45)} ${f(Y(0.76))} ${W} ${f(Y(0.92))} L ${W} ${f(H)} L 0 ${f(H)} Z" fill="${sand}"/>`;
    }
    case "city": {
      // A flat street line with a few plain blocks, a domed tower and a chimney.
      const C = G.city, c = desat(mix(gc, night ? C.night : C.day, C.mix), C.desat), base = Y(C.base);
      let s = `<rect y="${f(base)}" width="${W}" height="${f(H - base)}" fill="${c}"/>`;
      const lit: Array<[number, number, number]> = []; // blocks wide enough for a lit window
      for (const [x, bw, bh, kind] of C.blocks) {
        const X = W * (x + (r() - 0.5) * 0.02), Bw = W * bw, Bh = g.D * bh;
        if (Bw >= 12) lit.push([X, Bw, Bh]);
        s += `<rect x="${f(X)}" y="${f(base - Bh)}" width="${f(Bw)}" height="${f(Bh + 1)}" fill="${c}"/>`;
        if (kind === "dome") s += `<path d="M ${f(X - 2)} ${f(base - Bh)} a ${f(Bw / 2 + 2)} ${f(Bw / 2 + 2)} 0 0 1 ${f(Bw + 4)} 0 Z" fill="${c}"/>`;
      }
      // Lit windows, each inside a building: 3 px clear of its edges and of the street line.
      if (night || light === "twilight") {
        for (let k = 0; k < C.lights; k++) {
          const [X, Bw, Bh] = lit[Math.floor(r() * lit.length)]!;
          s += `<rect x="${f(X + 3 + r() * (Bw - 8))}" y="${f(base - 5 - r() * Math.max(0, Bh - 8))}" width="2" height="2" fill="${C.light}" opacity="0.8"/>`;
        }
      }
      return s;
    }
    default: {
      const [e, m] = G.arc;
      return (layered ? `<path d="M 0 ${f(Y(0.86))} Q ${f(W * 0.35)} ${f(Y(0.74))} ${W} ${f(Y(0.82))} L ${W} ${f(H)} L 0 ${f(H)} Z" fill="${far}" opacity="0.6"/>` : "")
        + `<path d="M 0 ${f(Y(e))} Q ${W / 2} ${f(Y(m))} ${W} ${f(Y(e))} L ${W} ${f(H)} L 0 ${f(H)} Z" fill="${gc}"/>`;
    }
  }
}

/** Lit part of the moon: phase 0 = new, 0.5 = full; the terminator is half an ellipse. */
function moonPath(cx: number, cy: number, r: number, phase: number): string {
  const c = Math.cos(2 * Math.PI * phase);
  const rx = r * Math.abs(c);
  const waxing = phase < 0.5;
  const outer = waxing ? 1 : 0;
  const inner = waxing ? (c > 0 ? 0 : 1) : c < 0 ? 0 : 1;
  return `M${f(cx)} ${f(cy - r)}A${f(r)} ${f(r)} 0 0 ${outer} ${f(cx)} ${f(cy + r)}A${f(rx)} ${f(r)} 0 0 ${inner} ${f(cx)} ${f(cy - r)}Z`;
}

/** Sun or moon centre: on the ground at 0 degrees, rising towards a fifth of the design height by 60 degrees. */
export function bodyCentre(g: Geo, x: number, altitudeDeg: number): number {
  const ground = arcY(g, x);
  const t = Math.sqrt(Math.min(Math.max(altitudeDeg, 0), 60) / 60);
  return ground - t * (ground - g.Y(0.2));
}

export function renderSkySvg(sky: SkyView, options: SkyOptions = {}): string {
  const id = options.id ?? "sky";
  const land = options.land ?? "hills";
  const g = geo(HEIGHTS[options.shape === "wide" ? "wide" : "tall"]);
  const { H, D, Y } = g;
  const w = V3.weather[sky.weather] ?? {};
  const A = V3.lanes as Record<string, number>, B = V3.bodies, F = V3.fog;
  const r = rng(options.seed ?? 1), out: string[] = [];
  const has = (o: SkyView["overlays"][number]) => sky.overlays.includes(o);
  const night = sky.light === "night";
  const [top, mid, bot] = sky.gradient;

  out.push(`<defs><linearGradient id="${id}-g" x1="0" y1="0" x2="0" y2="1"><stop data-stop="0" offset="0" stop-color="${top}"/><stop data-stop="1" offset="0.55" stop-color="${mid}"/><stop data-stop="2" offset="1" stop-color="${bot}"/></linearGradient></defs>`);
  out.push(`<g data-layer="sky"><rect width="${W}" height="${f(H)}" fill="url(#${id}-g)"/></g>`);

  // Sun or moon where the model puts them, unless the weather covers them. Night: a grey moon with its
  // phase and stars: one chance per cell of a staggered grid (so they spread evenly), each nudged
  // inside its cell and given its own size and brightness (so no rows show).
  const bodyX = (x: number) => W * (0.1 + 0.8 * x);
  const moonOn = has("moon") && sky.moon_x !== null && !w.hide_bodies;
  const mx = moonOn ? bodyX(sky.moon_x!) : -999, my = moonOn ? bodyCentre(g, mx, sky.moon_altitude_deg) : -999;
  if (has("stars") && !w.fog && !w.hide_bodies) {
    let s = `<g data-layer="stars" fill="#FFFFFF">`, i = 0;
    for (let y = 10; y < Y(B["star_top"]!); y += B["star_rows"]!) {
      for (let x = (i++ % 2 ? 13 : 0) + 6; x < W; x += B["star_cols"]!) {
        if (r() > B["stars"]! / 40) continue;
        const sx = x + (r() - 0.5) * 0.9 * B["star_cols"]!, sy = y + (r() - 0.5) * 0.9 * B["star_rows"]!;
        if (Math.hypot(sx - mx, sy - my) < S * B["moon_r"]! + 10) continue;
        const o = (B["star_opacity"]! * (0.6 + r() * 0.4)).toFixed(2), rad = (0.6 + r() * 0.9).toFixed(1);
        const tw = r() < 0.3 ? `<animate attributeName="opacity" values="${o};0.3;${o}" dur="${(3 + r() * 3).toFixed(1)}s" begin="-${(r() * 5).toFixed(1)}s" repeatCount="indefinite"/>` : "";
        s += `<circle cx="${sx.toFixed(1)}" cy="${sy.toFixed(1)}" r="${rad}" opacity="${o}">${tw}</circle>`;
      }
    }
    out.push(s + `</g>`);
  }
  if (moonOn) {
    const R = S * B["moon_r"]!;
    out.push(`<g data-layer="moon" data-phase="${sky.moon_phase.toFixed(4)}" data-x="${sky.moon_x!.toFixed(4)}" opacity="${w.fog ? F["sun_dim"] : 1}">`
      + `<circle cx="${f(mx)}" cy="${f(my)}" r="${f(R)}" fill="${B.moon}" opacity="${B["moon_dark_opacity"]}"/>`
      + `<path data-moon-lit d="${moonPath(mx, my, R, sky.moon_phase)}" fill="${B.moon}"/></g>`);
  }
  if (has("sun") && sky.sun_x !== null && !w.hide_bodies) {
    const bx = bodyX(sky.sun_x), by = bodyCentre(g, bx, sky.sun_altitude_deg);
    const R = S * B["sun_r"]! * (w.heat ? B["heat_scale"]! : 1), sunC = w.heat ? B.sun["heat"] : B.sun[sky.light];
    let s = `<g data-layer="sun" data-x="${sky.sun_x.toFixed(4)}" data-y="${f(by)}" opacity="${w.fog ? F["sun_dim"] : 1}">`;
    if (w.heat) s += `<circle cx="${f(bx)}" cy="${f(by)}" r="${f(R * (B["halo"]! + 0.5))}" fill="#FFFFFF" opacity="${(B["halo_opacity"]! * 0.6).toFixed(2)}"/>`;
    s += `<circle cx="${f(bx)}" cy="${f(by)}" r="${f(R * B["halo"]!)}" fill="#FFFFFF" opacity="${B["halo_opacity"]}"/><circle cx="${f(bx)}" cy="${f(by)}" r="${f(R)}" fill="${sunC}"/></g>`;
    out.push(s);
  }

  // Fog bands behind the land: crisp, see-through pills drifting slowly.
  const band = (y: number, h: number, op: number, x0: number, dx: number, dur: number) =>
    `<g opacity="${op}">${pill(x0, Y(y), W + 80 - x0, D * h, sky.fog)}<animateTransform attributeName="transform" type="translate" values="0 0;${dx} 0;0 0" dur="${dur}s" repeatCount="indefinite"/></g>`;
  if (w.fog === 1) out.push(`<g data-layer="fog-back">${band(0.72, 0.06, F["mist_opacity"]!, -30, -10, 30)}</g>`);
  if ((w.fog ?? 0) > 1) out.push(`<g data-layer="fog-back">${band(0.5, 0.1, F["fog_opacity"]! * 0.7, 40, 12, 36)}${band(0.68, 0.1, F["fog_opacity"]!, -30, -10, 32)}</g>`);

  // Precipitation fills the width, behind the clouds.
  const pre = precipitation(w, r, land, g, has("wind"));
  if (pre) out.push(`<g data-layer="precipitation">${pre}</g>`);

  // Clouds: one loop for all of them, upper and lower clouds taking turns around it. They glide right to
  // left and come back in on the right. The still frame (widgets, reduced motion) shows the laid-out
  // position. On mountains and city skylines the lower clouds pass in front of the land.
  const cloudsOut: string[] = [], frontOut: string[] = [], inFront = land === "mountains" || land === "city";
  let boltOut = "";
  const lanes = [
    { kinds: w.up ?? [], y0: A["top"]!, y1: A["split"]!, scale: A["up_scale"]! },
    { kinds: w.low ?? [], y0: A["split"]!, y1: A["bottom"]!, scale: 1 },
  ].map((ln) => {
    const lh = D * (ln.y1 - ln.y0);
    return {
      lh,
      shapes: ln.kinds.map((kind) => {
        let s = cloudShape(kind, (w.size ?? 1) * ln.scale, sky.cloud, w, sky.cloud_grey);
        if (s.h > lh) s = cloudShape(kind, ((w.size ?? 1) * ln.scale * lh) / s.h, sky.cloud, w, sky.cloud_grey); // fit the lane
        return s;
      }),
    };
  });
  const ring: Array<{ li: number; i: number; s: Shape }> = [];
  for (let i = 0; i < Math.max(lanes[0]!.shapes.length, lanes[1]!.shapes.length); i++) {
    lanes.forEach((ln, li) => { if (ln.shapes[i]) ring.push({ li, i, s: ln.shapes[i]! }); });
  }
  const m = A["margin"]!, ringW = ring.length ? W + Math.max(...ring.map((e) => e.s.w)) + 2 * m : 0, step = ringW / Math.max(1, ring.length);
  // Still-frame layout: spread across the card when the clouds fit; otherwise evenly round the loop.
  const edge = A["edge"]!, spare = W - 2 * edge - ring.reduce((t, e) => t + e.s.w, 0);
  let xs: number[];
  if (ring.length > 1 && spare > 0) {
    const gp = spare / ring.length;
    let at = edge + r() * gp;
    xs = ring.map((e) => { const v = at; at += e.s.w + gp; return v; });
  } else {
    // Start so the second cloud is still on the card: the first one then sits in the middle, the rest wrap to the left.
    const x0 = W * 0.05 + r() * Math.max(0, Math.min(W * 0.5, W * 0.95 - step - W * 0.05));
    xs = ring.map((_, k) => { const v = x0 + k * step; return v >= W ? v - ringW : v; });
  }
  // Room between each cloud and the next one round the loop, counted only where the two are in different lanes.
  const room = Math.min(Infinity, ...ring.map((e, k) => {
    const nx = (k + 1) % ring.length;
    return e.li !== ring[nx]!.li ? ((((xs[nx]! - xs[k]!) % ringW) + ringW) % ringW) - e.s.w : Infinity;
  }));
  const swing = room === Infinity ? 0 : (A["swing"]! * Math.max(0, room - 4)) / 2;
  const gap = room < 4 ? Math.max(A["gap"]!, 0.01) : A["gap"]!; // no room to pass: keep the heights apart
  const speed = (w.wind ? A["wind_speed"]! : A["speed"]!) * (w.speed ?? 1), dur = ringW / Math.max(0.05, speed);
  const swingSecs = swing > 0.5 && A["contrast"]! > 0 ? (2 * Math.PI * swing) / ((A["contrast"]! / 2) * speed) : 0;
  const sway = (li: number) => {
    if (!swingSecs) return "";
    const v = [...Array(25)].map((_, k) => `${f((li ? -1 : 1) * swing * Math.sin((2 * Math.PI * k) / 24))} 0`).join(";");
    return `<animateTransform attributeName="transform" type="translate" values="${v}" dur="${f(swingSecs)}s" begin="${f(STILL - swingSecs)}s" repeatCount="indefinite"/>`;
  };
  ring.forEach(({ li, i, s }, k) => {
    const lh = lanes[li]!.lh, xi = xs[k]!;
    const free = Math.max(0, lh - s.h - (D * gap) / 2), away = r() * A["drift"]! * free;
    const y = li ? Y(A["split"]!) + (D * gap) / 2 + away : Y(A["split"]!) - (D * gap) / 2 - s.h - away;
    // The cloud is drawn twice, one loop apart, so one copy is always coming in while the other leaves.
    const glide = `<animateTransform data-glide="1" attributeName="transform" type="translate" values="0 0;${f(-ringW)} 0" dur="${f(dur)}s" begin="${f(STILL - dur)}s" repeatCount="indefinite"/>`;
    (li && inFront ? frontOut : cloudsOut).push(`<g><g>${s.draw(xi, y)}<g transform="translate(${f(ringW)} 0)">${s.draw(xi, y)}</g>${glide}</g>${sway(li)}</g>`);
    // Thunder: one simple bolt under the first near cloud, in front of the land, travelling with the cloud.
    if (w.flash && li === 1 && i === 0) {
      const T = V3.thunder;
      const one = `<g transform="translate(${f(xi + s.w * 0.45)} ${f(y + s.h * 0.75)}) scale(${T.bolt_scale})"><path d="${T.path}" fill="${T.bolt}" stroke="${T.bolt}" stroke-width="2" stroke-linejoin="round"/></g>`;
      boltOut = `<g data-layer="bolt" opacity="0"><animate attributeName="opacity" values="0;0;1;0.3;1;0;0" keyTimes="0;0.4;0.42;0.45;0.47;0.55;1" dur="6s" repeatCount="indefinite"/><g><g>${one}<g transform="translate(${f(ringW)} 0)">${one}</g>${glide}</g>${sway(li)}</g></g>`;
    }
  });
  if (cloudsOut.length) out.push(`<g data-layer="clouds">${cloudsOut.join("")}</g>`);
  if (w.flash) {
    const fl = V3.thunder.flash;
    out.push(`<g data-layer="flash"><rect width="${W}" height="${f(H)}" fill="${V3.thunder.flash_colour}" opacity="0"><animate attributeName="opacity" values="0;0;${fl};${(fl / 4).toFixed(2)};${(fl * 0.75).toFixed(2)};0;0" keyTimes="0;0.4;0.42;0.45;0.47;0.55;1" dur="6s" repeatCount="indefinite"/></rect></g>`);
  }

  // Ground: the model's ground colour (snow-covered or desaturated by the weather); the far ridge leans to the sky.
  const far = mix(sky.horizon, bot!, V3.ground.far_mix);
  out.push(`<g data-layer="ground" data-horizon fill="${sky.horizon}">${ground(land, sky.horizon, far, sky.light, r, g)}</g>`);
  // Solid in front of the land: see-through pills would show a tower or a ridge through the cloud.
  if (frontOut.length) out.push(`<g data-layer="clouds-front">${frontOut.join("").replace(/ fill-opacity="[^"]*"/g, "")}</g>`);
  if (w.fog === 1) out.push(`<g data-layer="fog-front">${band(0.86, 0.08, F["mist_opacity"]! * 1.2, W * 0.17, 8, 34)}</g>`);
  if ((w.fog ?? 0) > 1) out.push(`<g data-layer="fog-front">${band(0.8, 0.14, F["fog_opacity"]!, W * 0.1, 8, 34)}</g>`);

  const detail: string[] = [];
  const [e, mArc] = V3.ground.arc;
  if (w.glaze && land === "hills") detail.push(`<path d="M 0 ${f(Y(e))} Q ${W / 2} ${f(Y(mArc))} ${W} ${f(Y(e))}" stroke="${V3.glaze}" stroke-width="2" fill="none" opacity="0.85"/>`);
  // Hail on the ground lies on the arch, so only on hills.
  if (w.hail && land === "hills") {
    for (let i = 0; i < V3.hail.resting; i++) {
      const x = W * (0.06 + i / V3.hail.resting + (r() - 0.5) * 0.04);
      detail.push(`<circle cx="${f(x)}" cy="${f(arcY(g, x) + 2.5)}" r="${(V3.hail.size * 0.8).toFixed(2)}" fill="${V3.hail.colour}" stroke="${V3.hail.edge}" stroke-width="0.8"/>`);
    }
  }
  if (w.heat) {
    for (let i = 0; i < 3; i++) {
      const y = Y(V3.heat["y"]! + i * 0.035);
      detail.push(`<path d="M 10 ${f(y)} q 15 -3 30 0 t 30 0 t 30 0 t 30 0 t 30 0 t 30 0 t 30 0 t 30 0 t 30 0" stroke="#FFFFFF" stroke-width="1.3" stroke-linecap="round" fill="none" opacity="${Math.max(0, V3.heat["shimmer"]! - i * 0.13).toFixed(2)}"><animateTransform attributeName="transform" type="translate" values="0 0;-15 0;0 0" dur="4s" repeatCount="indefinite"/></path>`);
    }
  }
  if (detail.length) out.push(`<g data-layer="ground-detail">${detail.join("")}</g>`);
  if (boltOut) out.push(boltOut);

  if (options.scrim) {
    const stops = (options.scrim === "top" ? TEXT_SCRIM_TOP : TEXT_SCRIM).map(([y, a]) => `<stop offset="${y}" stop-color="#000000" stop-opacity="${a}"/>`).join("");
    out.push(`<defs><linearGradient id="${id}-scrim" x1="0" y1="0" x2="0" y2="1">${stops}</linearGradient></defs><g data-layer="scrim"><rect width="${W}" height="${f(H)}" fill="url(#${id}-scrim)"/></g>`);
  }

  const a11y = options.label ? `role="img" aria-label="${esc(options.label)}"` : `aria-hidden="true"`;
  return (
    `<svg data-sky data-weather="${sky.weather}" data-light="${sky.light}" data-land="${land}" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${W} ${f(H)}" ` +
    `preserveAspectRatio="xMidYMax slice" ${a11y} style="display:block;inline-size:100%;block-size:100%">${out.join("")}</svg>`
  );
}

/**
 * Starts the sky's motion, or holds the still frame (the one widgets show) when the reader asks for
 * reduced motion. Call once the SVG is in the document.
 */
export function settleSky(svg: SVGSVGElement, reduceMotion: boolean): void {
  if (!reduceMotion) return;
  svg.pauseAnimations();
  svg.setCurrentTime(STILL);
}

const reducedMotion = () => typeof matchMedia === "function" && matchMedia("(prefers-reduced-motion: reduce)").matches;

/**
 * Draws the sky into `box`. A redraw (the minute tick) carries on from the old sky's moment in the loop,
 * so the clouds don't jump back.
 */
export function drawSky(box: HTMLElement, sky: SkyView, options: SkyOptions): void {
  const before = box.querySelector<SVGSVGElement>("svg[data-sky]")?.getCurrentTime();
  box.innerHTML = renderSkySvg(sky, options);
  const svg = box.querySelector<SVGSVGElement>("svg[data-sky]");
  if (!svg) return;
  if (reducedMotion()) settleSky(svg, true);
  else if (before) svg.setCurrentTime(before);
}

/** Holds every server-rendered sky on the page still when the reader asks for reduced motion. */
export function settleAllSkies(): void {
  if (!reducedMotion()) return;
  document.querySelectorAll<SVGSVGElement>("svg[data-sky]").forEach((svg) => settleSky(svg, true));
}

