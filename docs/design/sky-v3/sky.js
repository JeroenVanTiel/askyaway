// Sky art v3: drawn in the design language of the first mockups (see language.md). Shared by sheet.html and
// tuner.html. Every value worth tuning lives in SKY_DEFAULTS; the tuner edits a copy (P) and exports what changed.
const W = 280, H = 140;

const SKY_DEFAULTS = {
  // Sky gradient (top, middle, horizon), ground, cloud colour and the grey that rain clouds move towards.
  lights: {
    day:      { stops: ["#2069BC", "#4A96DD", "#8BC1EC"], ground: "#2C6A4C", cloud: "#F7FBFE", grey: "#7F8A9C" },
    golden:   { stops: ["#3F5E9C", "#C48A84", "#F3C493"], ground: "#4B3A44", cloud: "#FFF2E6", grey: "#857884" },
    twilight: { stops: ["#5B6A90", "#9D8698", "#BE9B9C"], ground: "#3E4A63", cloud: "#ECE4EA", grey: "#7A7D93" },
    night:    { stops: ["#0C1127", "#151D3C", "#222B4E"], ground: "#070A18", cloud: "#46507A", grey: "#262D48" },
  },
  // Cloud tones: how far a cloud moves from the light's cloud colour towards its grey.
  tone: { white: 0, light: 0.3, medium: 0.55, dark: 0.8 },
  // up / low: the clouds in the upper (far, slow) and lower (near, faster) lane.
  // Kinds: single, stacked, stair (staircase pair), band. size: cloud scale; speed: × lane speed.
  // Weather falls from the top of the card, drawn as in v2. rain: [streaks, streak length px, seconds per fall];
  // snow: [flakes, seconds per fall]; flake: smallest flake radius; snowWind: flakes blown sideways.
  weather: {
    clear:    { label: "Clear",         note: "sun with a halo; grey moon and a dot grid of stars" },
    partly:   { label: "Partly cloudy", note: "a single pill and a stacked cloud (Opa)", up: ["single"], low: ["stacked"], tone: "white", size: 1 },
    cloudy:   { label: "Cloudy",        note: "three clouds; a single pill in the middle", up: ["stacked", "stacked"], low: ["single"], tone: "white", size: 1.05, desat: 0.12 },
    overcast: { label: "Overcast",      note: "long bands in both lanes; the sky stays covered", up: ["band", "band"], low: ["band", "band"], tone: "light", size: 1.8, speed: 0.3, desat: 0.4, hideBodies: true },
    mist:     { label: "Mist",          note: "a thin band over the horizon and one over the land (Daan)", fog: 1, desat: 0.1 },
    fog:      { label: "Fog",           note: "hazy sky, three bands, pale sun", fog: 2, desat: 0.3 },
    drizzle:  { label: "Drizzle",       note: "light clouds; sparse, slow drizzle", up: ["single"], low: ["stacked"], tone: "light", size: 1, desat: 0.3, rain: [40, 6, 1.8], hideBodies: true },
    rain:     { label: "Rain",          note: "a staircase cloud and steady rain (Mama)", up: ["stair"], low: ["single"], tone: "medium", size: 1.05, desat: 0.35, darken: 0.08, rain: [55, 9, 0.9], hideBodies: true },
    downpour: { label: "Downpour",      note: "two staircases; dense, fast rain", up: ["stair"], low: ["stair"], tone: "medium", size: 1.1, desat: 0.4, darken: 0.18, rain: [120, 14, 0.5], hideBodies: true },
    thunder:  { label: "Thunderstorm",  note: "dark staircases; bolt and flash", up: ["stair"], low: ["stair"], tone: "dark", size: 1.15, desat: 0.4, darken: 0.28, rain: [65, 11, 0.6], flash: true, hideBodies: true },
    snow:     { label: "Snow",          note: "two light clouds; slow flakes (Lena)", up: ["single"], low: ["stacked"], tone: "light", size: 1, snow: [45, 6], desat: 0.1, snowGround: true, hideBodies: true },
    blizzard: { label: "Heavy snow",    note: "grey staircases; dense flakes blown sideways", up: ["stair"], low: ["stair"], tone: "medium", size: 1.15, desat: 0.45, snow: [110, 3.5], flake: 1, snowWind: true, snowGround: true, hideBodies: true },
    sleet:    { label: "Sleet",         note: "rain and wet flakes together", up: ["stair"], low: ["single"], tone: "medium", size: 1.05, desat: 0.4, rain: [24, 8, 0.9], snow: [24, 5], flake: 1.6, hideBodies: true },
    freezing: { label: "Freezing rain", note: "rain; an icy edge on the land", up: ["stair"], low: ["single"], tone: "medium", size: 1.05, desat: 0.45, rain: [50, 9, 0.9], glaze: true, hideBodies: true },
    hail:     { label: "Hail",          note: "dark staircases; icy pellets that bounce, some on the ground", up: ["stair"], low: ["stair"], tone: "dark", size: 1.1, desat: 0.35, darken: 0.12, hail: true, hideBodies: true },
    windy:    { label: "Windy",         note: "long thin pills moving fast; the middle one has a top pill", up: ["stacked"], low: ["single", "single"], tone: "white", size: 1, wind: true },
    rainwind: { label: "Rain + wind",   note: "rain slanted further, faster clouds", up: ["stair"], low: ["single"], tone: "medium", size: 1.05, desat: 0.35, darken: 0.08, rain: [55, 9, 1.2], wind: true, hideBodies: true },
    storm:    { label: "Storm",         note: "gusts of 90 km/h or more: dark staircases racing, rain blown almost sideways", up: ["stair"], low: ["stair"], tone: "dark", size: 1.15, desat: 0.45, darken: 0.25, rain: [90, 14, 0.55], wind: true, storm: true, speed: 1.6, hideBodies: true },
    heat:     { label: "Heat",          note: "≥ 35 °C; bigger sun, two halos, shimmer", heat: true },
  },
  clouds: {
    // Measured on the Opa and Mama cards of the first mockups. Heights are shares of the sky height.
    singleH: 0.13, singleRatio: 0.3, singleOpacity: 0.9,
    baseH: 0.13, baseRatio: 0.26, topWidth: 0.47, topHeight: 1.08, topRise: 0.38, topInset: 0.23, pillOpacity: 0.95,
    stairH: 0.145, stairRatio: 0.25, frontScale: 0.73, frontX: 0.55, frontY: 0.55, backShade: 0.14,
    bandH: 0.07, bandWidth: 0.75, bandOpacity: 0.92,
    windStretch: 1.7, windThin: 0.7,
  },
  // Two lanes. Clouds hug the line between them: gap is the height between an upper and a lower cloud (below 0
  // they share part of their height); drift is how much of the rest of its lane a cloud may wander away from that
  // line (0 = all on the line, 1 = anywhere in the lane).
  // All clouds share one loop and one average speed (px per second), so they never catch up with each other.
  // The lanes still move at different speeds: they swing in opposite directions, one hurrying while the other
  // lingers. swing is the share of the room between neighbours the swing may use (it never uses more, so clouds
  // never overlap); contrast is the biggest speed difference between the lanes, as a share of the speed.
  lanes: { top: 0.24, split: 0.53, bottom: 0.8, gap: -0.14, drift: 0.1, upScale: 0.88, speed: 2.8, swing: 0.8, contrast: 0.6, windSpeed: 22 },
  bodies: { sun: "#FFE7A0", sunGolden: "#FFD08A", sunDawn: "#FFDDA8", sunHeat: "#FFF6DA", sunR: 0.12, halo: 1.6, haloOpacity: 0.25, moon: "#878788", moonR: 0.1, stars: 26, starOpacity: 0.85 },
  rain: { opacity: 0.55, width: 1, slant: 0.12, windSlant: 0.55, stormSlant: 1.1 },
  snow: { opacity: 0.88, blow: 0.5 },
  quiet: 0.1,
  fog: { haze: 0.38, mistOpacity: 0.55, fogOpacity: 0.75, sunDim: 0.55, day: "#F4F2F2", dawn: "#E9DFE2", night: "#5A6282" },
  thunder: { bolt: "#FFDD5C", boltScale: 0.55, flash: 0.4 },
  hail: { count: 16, size: 1.8, resting: 8, colour: "#F4F7FF", edge: "#A9BCD4" },
  heat: { shimmer: 0.55, haze: 0.3, y: 0.76 },
  snowGround: { day: "#DCE4EC", night: "#7D86A0" },
  glaze: "#CFE8FF",
};

const LIGHT_META = {
  day: { label: "Day", time: "12:40" }, golden: { label: "Golden hour", time: "18:10" },
  twilight: { label: "Dawn", time: "07:40" }, night: { label: "Night", time: "23:40" },
};
const COLS = ["day", "golden", "twilight", "night"];
const LANDS = [
  { id: "hills", label: "Hills", note: "default: one shallow arc" },
  { id: "mountains", label: "Mountains", note: "elevation, relief" },
  { id: "coast", label: "Coast", note: "near the sea" },
  { id: "flat", label: "Flat land", note: "low, open: the same arch as hills" },
  { id: "dunes", label: "Desert", note: "arid climate" },
  { id: "city", label: "City", note: "large population (Lena)" },
];

let P = JSON.parse(JSON.stringify(SKY_DEFAULTS));
const weatherList = () => Object.entries(P.weather).map(([id, w]) => ({ id, ...w }));

const hex = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16));
const toHex = c => "#" + c.map(v => Math.max(0, Math.min(255, Math.round(v))).toString(16).padStart(2, "0")).join("");
const mix = (a, b, t) => toHex(hex(a).map((v, i) => v + (hex(b)[i] - v) * t));
const desat = (c, t) => { const [r, g, b] = hex(c); const l = 0.3 * r + 0.59 * g + 0.11 * b; return toHex([r, g, b].map(v => v + (l - v) * t)); };
const darken = (c, t) => mix(c, "#000000", t);
const lighten = (c, t) => mix(c, "#FFFFFF", t);
const f = n => n.toFixed(1);
function rng(seed) { return () => { seed |= 0; seed = seed + 0x6D2B79F5 | 0; let t = Math.imul(seed ^ seed >>> 15, 1 | seed); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
const pill = (x, y, w, h, fill, op = 1) => `<rect x="${f(x)}" y="${f(y)}" width="${f(w)}" height="${f(h)}" rx="${f(h / 2)}" fill="${fill}"${op < 1 ? ` fill-opacity="${op}"` : ""}/>`;

// The ground arc: y at x (the shallow arc of the mockups).
const ARC = [0.93, 0.78];
const arcY = x => { const t = x / W; return H * ((1 - t) ** 2 * ARC[0] + 2 * t * (1 - t) * ARC[1] + t * t * ARC[0]); };

// One cloud of a given kind: its shape (drawn with x, y = top-left of the bounding box) and its size.
function cloudShape(kind, k, c, w, grey) {
  const C = P.clouds;
  if (kind === "band") {
    const h = H * C.bandH * k, bw = W * C.bandWidth * Math.min(k, 1.25);
    return { w: bw, h, draw: (x, y) => pill(x, y, bw, h, c, C.bandOpacity) };
  }
  if (kind === "single") {
    let h = H * C.singleH * k, bw = h / C.singleRatio;
    if (w.wind) { bw *= C.windStretch; h *= C.windThin; }
    return { w: bw, h, draw: (x, y) => pill(x, y, bw, h, c, C.singleOpacity) };
  }
  if (kind === "stacked") {
    // In wind the base stretches and thins like a single pill; the top pill keeps its usual length.
    let h = H * C.baseH * k, bw = h / C.baseRatio;
    const tw = bw * C.topWidth;
    if (w.wind) { bw *= C.windStretch; h *= C.windThin; }
    const th = h * C.topHeight, rise = th * C.topRise;
    return { w: bw, h: h + rise, draw: (x, y) => pill(x + bw * C.topInset, y, tw, th, c, C.pillOpacity) + pill(x, y + rise, bw, h, c, C.pillOpacity) };
  }
  // Staircase: a bigger, darker back pill and a smaller, lighter front pill lower and to the right.
  const hb = H * C.stairH * k, wb = hb / C.stairRatio, hf = hb * C.frontScale, wf = wb * C.frontScale;
  const fx = wb * C.frontX, fy = hb * C.frontY, back = mix(c, grey, C.backShade);
  return { w: Math.max(wb, fx + wf), h: fy + hf, draw: (x, y) => pill(x, y, wb, hb, back) + pill(x + fx, y + fy, wf, hf, c) };
}

// Weather as in v2: rain streaks, swaying flakes and bouncing hail, all falling from the top of the card.
function precipitation(w, r, land) {
  const R = P.rain, S = P.snow, Hl = P.hail, out = [];
  if (w.rain) {
    const [count, len, secs] = w.rain, slant = w.storm ? R.stormSlant : w.wind ? R.windSlant : R.slant;
    // Storm rain blows far to the left while it falls, so it starts over a wider strip to fill the card.
    const reach = W + 60 + (w.storm ? slant * H : 0);
    for (let i = 0; i < count; i++) {
      const x = r() * reach - 10, y = r() * H;
      out.push(`<line x1="${f(x)}" y1="${f(y - H)}" x2="${f(x - slant * len)}" y2="${f(y - H + len)}" stroke="#FFFFFF" stroke-width="${R.width}" stroke-linecap="round" opacity="${R.opacity}">`
        + `<animateTransform attributeName="transform" type="translate" values="0 0;${f(-slant * H)} ${H}" dur="${secs}s" begin="-${(r() * secs).toFixed(2)}s" repeatCount="indefinite"/></line>`);
    }
  }
  if (w.snow) {
    const [count, secs] = w.snow, blow = w.snowWind ? S.blow * H : 0;
    for (let i = 0; i < count; i++) {
      const x = r() * (W + 40 + blow), y = r() * H, sway = 6 + r() * 6;
      out.push(`<circle cx="${f(x)}" cy="${f(y - H)}" r="${((w.flake || 0.9) + r() * 1.2).toFixed(2)}" fill="#FFFFFF" opacity="${S.opacity}">`
        + `<animateTransform attributeName="transform" type="translate" values="0 0;${f(sway - blow / 2)} ${H / 2};${f(-blow)} ${H}" dur="${secs}s" begin="-${(r() * secs).toFixed(2)}s" repeatCount="indefinite"/></circle>`);
    }
  }
  if (w.hail) for (let i = 0; i < Hl.count; i++) {
    const x = r() * W, rr = Hl.size + r() * 1.2, secs = 0.7 + r() * 0.3;
    out.push(`<circle cx="${f(x)}" cy="0" r="${rr.toFixed(2)}" fill="${Hl.colour}" stroke="${Hl.edge}" stroke-width="0.8">`
      // On the coast the pellets drop into the sea (drawn over them) at the same speed instead of bouncing on it.
      + (land === "coast"
        ? `<animate attributeName="cy" values="0;${f(H)};${f(H)}" keyTimes="0;0.81;1" dur="${secs.toFixed(2)}s" begin="-${(r() * secs).toFixed(2)}s" repeatCount="indefinite"/></circle>`
        : `<animate attributeName="cy" values="0;${f(H * 0.86)};${f(H * 0.8)};${f(H * 0.86)}" keyTimes="0;0.7;0.85;1" dur="${secs.toFixed(2)}s" begin="-${(r() * secs).toFixed(2)}s" repeatCount="indefinite"/></circle>`));
  }
  return out.join("");
}

function sky(light, w, seed, land = "hills") {
  const L = P.lights[light], C = P.clouds, A = P.lanes, B = P.bodies, F = P.fog;
  const r = rng(seed), out = [], night = light === "night";
  let [top, mid, bot] = L.stops;
  const adj = c => { if (w.desat) c = desat(c, w.desat); if (w.darken) c = darken(c, w.darken); return c; };
  top = adj(top); mid = adj(mid); bot = adj(bot);
  const fogC = night ? F.night : light === "day" ? F.day : F.dawn;
  if (w.fog > 1) { top = mix(top, fogC, F.haze * 0.6); mid = mix(mid, fogC, F.haze); bot = mix(bot, fogC, F.haze * 1.3); }
  if (w.heat) { bot = mix(lighten(bot, 0.3), "#FFE2B0", night ? 0 : P.heat.haze); mid = lighten(mid, 0.12); }
  out.push(`<defs><linearGradient id="g${seed}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${top}"/><stop offset="0.55" stop-color="${mid}"/><stop offset="1" stop-color="${bot}"/></linearGradient>
    <clipPath id="c${seed}"><rect width="${W}" height="${H}" rx="18"/></clipPath>
    <filter id="qb${seed}" x="-20%" y="-50%" width="140%" height="200%"><feGaussianBlur stdDeviation="6"/></filter>
    <mask id="q${seed}"><rect width="${W}" height="${H}" fill="#fff"/><g filter="url(#qb${seed})" fill="${toHex([0, 0, 0].map(() => P.quiet * 255))}"><rect x="8" y="8" width="100" height="40" rx="12"/><rect x="${W - 64}" y="12" width="56" height="30" rx="12"/></g></mask></defs>`);
  out.push(`<g clip-path="url(#c${seed})"><rect width="${W}" height="${H}" fill="url(#g${seed})"/>`);

  // Sun or moon, right of the time. Dawn: the sun sits on the horizon. Night: a flat grey moon and a star grid.
  const pos = { day: [0.6, 0.27], golden: [0.74, 0.56], twilight: [0.7, 0.74], night: [0.66, 0.24] }[light];
  const bx = W * pos[0], by = H * pos[1];
  if (!w.hideBodies) {
    if (night) {
      if (!w.fog) {
        let s = `<g fill="#FFFFFF">`, i = 0;
        for (let y = 10; y < H * 0.62; y += 22) for (let x = (i++ % 2 ? 13 : 0) + 6; x < W; x += 26) {
          if (Math.hypot(x - bx, y - by) < H * B.moonR + 10 || r() > B.stars / 40) continue;
          const tw = r() < 0.3 ? `<animate attributeName="opacity" values="${B.starOpacity};0.3;${B.starOpacity}" dur="${(3 + r() * 3).toFixed(1)}s" begin="-${(r() * 5).toFixed(1)}s" repeatCount="indefinite"/>` : "";
          s += `<circle cx="${x}" cy="${y}" r="${r() < 0.4 ? 1.3 : 0.8}" opacity="${B.starOpacity}">${tw}</circle>`;
        }
        out.push(s + `</g>`);
      }
      out.push(`<circle cx="${f(bx)}" cy="${f(by)}" r="${f(H * B.moonR)}" fill="${B.moon}" opacity="${w.fog ? F.sunDim : 1}"/>`);
    } else {
      const R = H * B.sunR * (w.heat ? 1.25 : 1), sunC = w.heat ? B.sunHeat : light === "golden" ? B.sunGolden : light === "twilight" ? B.sunDawn : B.sun;
      let s = `<g opacity="${w.fog > 1 ? F.sunDim : 1}">`;
      if (w.heat) s += `<circle cx="${f(bx)}" cy="${f(by)}" r="${f(R * (B.halo + 0.5))}" fill="#FFFFFF" opacity="${(B.haloOpacity * 0.6).toFixed(2)}"/>`;
      s += `<circle cx="${f(bx)}" cy="${f(by)}" r="${f(R * B.halo)}" fill="#FFFFFF" opacity="${B.haloOpacity}"/><circle cx="${f(bx)}" cy="${f(by)}" r="${f(R)}" fill="${sunC}"/></g>`;
      out.push(s);
    }
  }

  // Fog and mist bands behind the land: crisp, see-through pills drifting slowly.
  const band = (y, h, op, x0, dx, dur) => `<g opacity="${op}">${pill(x0, H * y, W + 80 - x0, H * h, fogC)}<animateTransform attributeName="transform" type="translate" values="0 0;${dx} 0;0 0" dur="${dur}s" repeatCount="indefinite"/></g>`;
  if (w.fog === 1) out.push(band(0.72, 0.06, F.mistOpacity, -30, -10, 30));
  if (w.fog > 1) out.push(band(0.5, 0.1, F.fogOpacity * 0.7, 40, 12, 36), band(0.68, 0.1, F.fogOpacity, -30, -10, 32));

  // Precipitation that fills the width, behind the clouds; quieter around the time and the temperature.
  const pre = precipitation(w, r, land);
  if (pre) out.push(`<g mask="url(#q${seed})">${pre}</g>`);

  // Clouds: one loop for all of them, upper and lower clouds taking turns around it. They glide right to left
  // and come back in on the right. The still frame (widgets, the PNG at 2.6 s) shows the laid-out position.
  // On mountains and city skylines the lower clouds pass in front of the land, so peaks and towers don't hide them.
  const STILL = 2.6, cloudsOut = [], frontOut = [], inFront = land === "mountains" || land === "city"; let boltOut = "";
  let c = mix(L.cloud, L.grey, P.tone[w.tone] ?? 0);
  if (w.desat) c = desat(c, w.desat * 0.5);
  const lanes = [
    { kinds: w.up || [], y0: A.top, y1: A.split, scale: A.upScale },
    { kinds: w.low || [], y0: A.split, y1: A.bottom, scale: 1 },
  ].map(ln => {
    const lh = H * (ln.y1 - ln.y0);
    return { lh, shapes: ln.kinds.map(kind => {
      let s = cloudShape(kind, (w.size || 1) * ln.scale, c, w, L.grey);
      if (s.h > lh) s = cloudShape(kind, (w.size || 1) * ln.scale * lh / s.h, c, w, L.grey);   // fit the lane
      return { kind, ...s };
    }) };
  });
  const ring = [];
  for (let i = 0; i < Math.max(lanes[0].shapes.length, lanes[1].shapes.length); i++)
    lanes.forEach((ln, li) => { if (ln.shapes[i]) ring.push({ li, i, s: ln.shapes[i] }); });
  const m = 12, D = ring.length ? W + Math.max(...ring.map(e => e.s.w)) + 2 * m : 0, step = D / Math.max(1, ring.length);
  // Still-frame layout: spread across the card when the clouds fit, so a widget shows all of them; otherwise
  // evenly round the loop.
  const edge = 8, spare = W - 2 * edge - ring.reduce((t, e) => t + e.s.w, 0);
  let xs;
  if (ring.length > 1 && spare > 0) {
    const g = spare / ring.length;
    let at = edge + r() * g;
    xs = ring.map(e => { const v = at; at += e.s.w + g; return v; });
  } else {
    // Start so the second cloud is still on the card: the first one then sits in the middle, the rest wrap to the left.
    const x0 = W * 0.05 + r() * Math.max(0, Math.min(W * 0.5, W * 0.95 - step - W * 0.05));
    xs = ring.map((e, k) => { const v = x0 + k * step; return v >= W ? v - D : v; });   // wrapping earlier would make a cloud pop in on the right
  }
  // Room between each cloud and the next one round the loop, counted only where the two are in different lanes.
  const room = Math.min(Infinity, ...ring.map((e, k) => {
    const n = (k + 1) % ring.length;
    return e.li !== ring[n].li ? (((xs[n] - xs[k]) % D) + D) % D - e.s.w : Infinity;
  }));
  const swing = room === Infinity ? 0 : A.swing * Math.max(0, room - 4) / 2;
  const gap = room < 4 ? Math.max(A.gap, 0.01) : A.gap;   // no room to pass: keep the heights apart
  const speed = (w.wind ? A.windSpeed : A.speed) * (w.speed ?? 1), dur = D / Math.max(0.05, speed);
  const swingSecs = swing > 0.5 && A.contrast > 0 ? 2 * Math.PI * swing / (A.contrast / 2 * speed) : 0;
  const sway = li => {
    if (!swingSecs) return "";
    const n = 24, v = [...Array(n + 1)].map((_, k) => `${f((li ? -1 : 1) * swing * Math.sin(2 * Math.PI * k / n))} 0`).join(";");
    return `<animateTransform attributeName="transform" type="translate" values="${v}" dur="${f(swingSecs)}s" begin="${f(STILL - swingSecs)}s" repeatCount="indefinite"/>`;
  };
  ring.forEach(({ li, i, s }, k) => {
    const lh = lanes[li].lh, xi = xs[k];
    const free = Math.max(0, lh - s.h - H * gap / 2), away = r() * A.drift * free;
    const y = li ? H * (A.split + gap / 2) + away : H * (A.split - gap / 2) - s.h - away;
    // The cloud is drawn twice, one loop apart, so one copy is always coming in while the other leaves.
    const body = () => s.draw(xi, y);
    const glide = `<animateTransform data-glide="1" attributeName="transform" type="translate" values="0 0;${f(-D)} 0" dur="${f(dur)}s" begin="${f(STILL - dur)}s" repeatCount="indefinite"/>`;
    (li && inFront ? frontOut : cloudsOut).push(`<g><g>${body("a")}<g transform="translate(${f(D)} 0)">${body("b")}</g>${glide}</g>${sway(li)}</g>`);
    // Thunder: one simple bolt under the first near cloud, in front of the land, travelling with the cloud.
    if (w.flash && li === 1 && i === 0) {
      const T = P.thunder, path = `M 6 0 L 22 0 L 13 19 L 26 19 L 1 58 L 7 31 L -5 31 Z`;
      const one = `<g transform="translate(${f(xi + s.w * 0.45)} ${f(y + s.h * 0.75)}) scale(${T.boltScale})"><path d="${path}" fill="${T.bolt}" stroke="${T.bolt}" stroke-width="2" stroke-linejoin="round"/></g>`;
      boltOut = `<g opacity="0"><animate attributeName="opacity" values="0;0;1;0.3;1;0;0" keyTimes="0;0.4;0.42;0.45;0.47;0.55;1" dur="6s" repeatCount="indefinite"/><g><g>${one}<g transform="translate(${f(D)} 0)">${one}</g>${glide}</g>${sway(li)}</g></g>`;
    }
  });
  out.push(cloudsOut.join(""));
  if (w.flash) out.push(`<rect width="${W}" height="${H}" fill="#E6E2FF" opacity="0"><animate attributeName="opacity" values="0;0;${P.thunder.flash};${(P.thunder.flash / 4).toFixed(2)};${(P.thunder.flash * 0.75).toFixed(2)};0;0" keyTimes="0;0.4;0.42;0.45;0.47;0.55;1" dur="6s" repeatCount="indefinite"/></rect>`);

  // Ground
  let g = L.ground;
  if (w.desat) g = desat(g, w.desat * 0.6);
  if (w.snowGround) g = night ? P.snowGround.night : light === "day" ? P.snowGround.day : mix("#E8E2E4", L.stops[2], 0.3);
  out.push(ground(land, g, mix(g, bot, 0.45), light, r));
  // Solid in front of the land: see-through pills would show a tower or a ridge through the cloud.
  out.push(frontOut.join("").replace(/ fill-opacity="[^"]*"/g, ""));
  if (w.fog === 1) out.push(band(0.86, 0.08, F.mistOpacity * 1.2, W * 0.17, 8, 34));
  if (w.fog > 1) out.push(band(0.8, 0.14, F.fogOpacity, W * 0.1, 8, 34));
  if (w.glaze && (land === "hills" || land === "flat")) out.push(`<path d="M 0 ${f(H * ARC[0])} Q ${W / 2} ${f(H * ARC[1])} ${W} ${f(H * ARC[0])}" stroke="${P.glaze}" stroke-width="2" fill="none" opacity="0.85"/>`);
  // Hail on the ground lies on the arch, so only on hills and flat land.
  if (w.hail && (land === "hills" || land === "flat")) for (let i = 0; i < P.hail.resting; i++) { const x = W * (0.06 + i / P.hail.resting + (r() - 0.5) * 0.04); out.push(`<circle cx="${f(x)}" cy="${f(arcY(x) + 2.5)}" r="${(P.hail.size * 0.8).toFixed(2)}" fill="${P.hail.colour}" stroke="${P.hail.edge}" stroke-width="0.8"/>`); }
  if (w.heat) for (let i = 0; i < 3; i++) { const y = H * (P.heat.y + i * 0.035); out.push(`<path d="M 10 ${f(y)} q 15 -3 30 0 t 30 0 t 30 0 t 30 0 t 30 0 t 30 0 t 30 0 t 30 0 t 30 0" stroke="#FFFFFF" stroke-width="1.3" stroke-linecap="round" fill="none" opacity="${Math.max(0, P.heat.shimmer - i * 0.13).toFixed(2)}"><animateTransform attributeName="transform" type="translate" values="0 0;-15 0;0 0" dur="4s" repeatCount="indefinite"/></path>`); }
  out.push(boltOut);

  // Time and temperature, to check legibility.
  out.push(`<text x="16" y="38" font-size="28" font-weight="300" fill="#fff">${LIGHT_META[light].time}</text>`);
  out.push(`<text x="${W - 16}" y="34" font-size="17" text-anchor="end" fill="#fff">${w.heat ? "38°" : w.snowGround || w.id === "freezing" || w.id === "sleet" ? "−1°" : "14°"}</text>`);
  out.push(`</g>`);
  return `<svg width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" xmlns="http://www.w3.org/2000/svg">${out.join("")}</svg>`;
}

// Ground shapes: flat silhouettes. Hills is the mockups' single shallow arc; at dawn and golden hour a lighter
// far ridge adds depth (Daan).
function ground(land, g, far, light, r) {
  const night = light === "night", layered = light === "twilight" || light === "golden";
  switch (land) {
    case "mountains":
      return `<path d="M 0 ${H * 0.8} L ${W * 0.18} ${H * 0.56} L ${W * 0.3} ${H * 0.68} L ${W * 0.46} ${H * 0.5} L ${W * 0.64} ${H * 0.72} L ${W * 0.8} ${H * 0.58} L ${W} ${H * 0.74} L ${W} ${H} L 0 ${H} Z" fill="${far}" stroke="${far}" stroke-width="6" stroke-linejoin="round"/>`
        + `<path d="M 0 ${H * 0.9} L ${W * 0.24} ${H * 0.76} L ${W * 0.42} ${H * 0.85} L ${W * 0.64} ${H * 0.74} L ${W * 0.88} ${H * 0.87} L ${W} ${H * 0.84} L ${W} ${H} L 0 ${H} Z" fill="${g}" stroke="${g}" stroke-width="6" stroke-linejoin="round"/>`;
    case "coast": {
      const sea = mix(far, night ? "#1B2A4A" : "#2D5C86", 0.4);
      return `<path d="M ${W * 0.6} ${H * 0.84} Q ${W * 0.8} ${H * 0.68} ${W} ${H * 0.74} L ${W} ${H * 0.86} Z" fill="${far}"/>`
        + `<rect y="${H * 0.84}" width="${W}" height="${H * 0.16}" fill="${sea}"/>`
        + pill(W * 0.12, H * 0.88, W * 0.16, 2, "#FFFFFF", night ? 0.25 : 0.45) + pill(W * 0.5, H * 0.93, W * 0.22, 2, "#FFFFFF", night ? 0.2 : 0.35)
        + `<path d="M 0 ${H * 0.9} Q ${W * 0.2} ${H * 0.84} ${W * 0.36} ${H} L 0 ${H} Z" fill="${g}"/>`;
    }
    case "dunes": {
      const sand = mix(g, night ? "#3B3446" : "#C79A5B", 0.6), sandFar = mix(sand, far, 0.45);
      return `<path d="M 0 ${H * 0.84} Q ${W * 0.3} ${H * 0.7} ${W * 0.62} ${H * 0.84} Q ${W * 0.82} ${H * 0.74} ${W} ${H * 0.8} L ${W} ${H} L 0 ${H} Z" fill="${sandFar}"/>`
        + `<path d="M 0 ${H * 0.95} Q ${W * 0.45} ${H * 0.76} ${W} ${H * 0.92} L ${W} ${H} L 0 ${H} Z" fill="${sand}"/>`;
    }
    case "city": {
      // As in Lena's card: a flat street line with a few plain blocks, a domed tower and a chimney.
      g = desat(mix(g, night ? "#171A38" : "#3C4658", 0.75), 0.4);
      const base = H * 0.88;
      let s = `<rect y="${f(base)}" width="${W}" height="${f(H - base)}" fill="${g}"/>`;
      const blocks = [[0.04, 0.2, 0.06], [0.42, 0.06, 0.2, "dome"], [0.53, 0.2, 0.08], [0.8, 0.03, 0.3], [0.86, 0.13, 0.11]];
      const lit = [];   // blocks wide enough for a lit window
      for (const [x, bw, bh, kind] of blocks) {
        const X = W * (x + (r() - 0.5) * 0.02), Bw = W * bw, Bh = H * bh;
        if (Bw >= 12) lit.push([X, Bw, Bh]);
        s += `<rect x="${f(X)}" y="${f(base - Bh)}" width="${f(Bw)}" height="${f(Bh + 1)}" fill="${g}"/>`;
        if (kind === "dome") s += `<path d="M ${f(X - 2)} ${f(base - Bh)} a ${f(Bw / 2 + 2)} ${f(Bw / 2 + 2)} 0 0 1 ${f(Bw + 4)} 0 Z" fill="${g}"/>`;
      }
      // Lit windows, each inside a building: 3 px clear of its edges and of the street line.
      if (night || light === "twilight") for (let k = 0; k < 14; k++) {
        const [X, Bw, Bh] = lit[Math.floor(r() * lit.length)];
        s += `<rect x="${f(X + 3 + r() * (Bw - 8))}" y="${f(base - 5 - r() * Math.max(0, Bh - 8))}" width="2" height="2" fill="#FFD98A" opacity="0.8"/>`;
      }
      return s;
    }
    default:
      return (layered ? `<path d="M 0 ${f(H * 0.86)} Q ${W * 0.35} ${f(H * 0.74)} ${W} ${f(H * 0.82)} L ${W} ${H} L 0 ${H} Z" fill="${far}" opacity="0.6"/>` : "")
        + `<path d="M 0 ${f(H * ARC[0])} Q ${W / 2} ${f(H * ARC[1])} ${W} ${f(H * ARC[0])} L ${W} ${H} L 0 ${H} Z" fill="${g}"/>`;
  }
}

// One table: a row per item, a column per light.
function skyTable(rows, rowLabel, cell) {
  const head = `<tr><th></th>${COLS.map(c => `<th>${LIGHT_META[c].label}</th>`).join("")}</tr>`;
  return `<table>${head}${rows.map((row, i) => `<tr><td class="label">${rowLabel(row)}</td>${COLS.map((c, j) => `<td>${cell(row, c, i * 10 + j + 1)}</td>`).join("")}</tr>`).join("")}</table>`;
}
