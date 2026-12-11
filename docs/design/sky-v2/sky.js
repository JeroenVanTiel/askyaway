// Sky art v2: the drawing code shared by sheet.html (the review sheet) and tuner.html (the tuning page).
// Every value worth tuning lives in SKY_DEFAULTS. The tuner edits a copy (P) and exports only what changed;
// those changes are then written back into SKY_DEFAULTS so the sheet and the tuner always agree.
const W = 280, H = 140;

const SKY_DEFAULTS = {
  lights: {
    day:      { stops: ["#1B63B8", "#4E9BE0", "#B9DDF4"], ground: "#35664A", white: "#FFFFFF" },
    golden:   { stops: ["#4E7DB8", "#E2A87A", "#F6D6A8"], ground: "#4E3A3C", white: "#FFF1E4" },
    twilight: { stops: ["#51668F", "#B08E9A", "#F1C9A4"], ground: "#3A3A4E", white: "#EADCE6" },
    night:    { stops: ["#0A0F24", "#1A2346", "#2B3458"], ground: "#121521", white: "#66709A" },
  },
  // Cloud tones: how far the pill moves from the light's "white" towards grey.
  tone: { white: 0, light: 0.28, medium: 0.48, dark: 0.68 },
  // pills: number of clouds (never more than 3); size: cloud scale, larger for heavier weather; speed: × the cloud speed; wide: overcast-style long pills;
  // rain: [count, length, seconds per fall]; snow: [count, seconds per fall]; flake: smallest flake radius.
  weather: {
    clear:    { label: "Clear",         note: "sun or moon, stars" },
    partly:   { label: "Partly cloudy", note: "2 small white clouds", pills: 2, tone: "white", size: 0.9 },
    cloudy:   { label: "Cloudy",        note: "3 white clouds; sun half behind one", pills: 3, tone: "white", size: 0.95, desat: 0.15, tuck: true },
    overcast: { label: "Overcast",      note: "2 wide light-grey bands", pills: 2, tone: "light", wide: true, size: 1.75, speed: 0.15, desat: 0.45, hideBodies: true },
    mist:     { label: "Mist",          note: "soft bands; sun stays clear", fog: 1, desat: 0.15 },
    fog:      { label: "Fog",           note: "hazy sky, thick bands, pale sun", fog: 2, desat: 0.35 },
    drizzle:  { label: "Drizzle",       note: "3 light-grey clouds; sparse, slow", pills: 3, tone: "light", size: 1, desat: 0.35, rain: [21, 5, 2], hideBodies: true },
    rain:     { label: "Rain",          note: "3 grey clouds; steady", pills: 3, tone: "medium", size: 1.05, desat: 0.4, darken: 0.1, rain: [55, 9, 0.9], hideBodies: true },
    downpour: { label: "Downpour",      note: "3 large grey clouds; dense, fast", pills: 3, tone: "medium", size: 1.15, desat: 0.45, darken: 0.2, rain: [120, 14, 0.5], hideBodies: true },
    thunder:  { label: "Thunderstorm",  note: "3 large dark clouds; bolt and flash", pills: 3, tone: "dark", size: 1.2, desat: 0.45, darken: 0.3, rain: [65, 11, 0.6], flash: true, hideBodies: true },
    snow:     { label: "Snow",          note: "3 light-grey clouds; slow flakes", pills: 3, tone: "light", size: 1.05, desat: 0.3, snow: [45, 6], snowGround: true, hideBodies: true },
    blizzard: { label: "Heavy snow",    note: "3 large grey clouds; dense", pills: 3, tone: "medium", size: 1.2, desat: 0.5, snow: [110, 3.5], flake: 1, snowGround: true, hideBodies: true },
    sleet:    { label: "Sleet",         note: "3 grey clouds; rain and wet flakes", pills: 3, tone: "medium", size: 1.1, desat: 0.45, rain: [24, 8, 0.9], snow: [24, 5], flake: 1.6, hideBodies: true },
    freezing: { label: "Freezing rain", note: "3 grey clouds; icy hill edge", pills: 3, tone: "medium", size: 1.1, desat: 0.5, rain: [50, 9, 0.9], glaze: true, hideBodies: true },
    hail:     { label: "Hail",          note: "3 dark clouds; icy pellets, some on the ground", pills: 3, tone: "dark", size: 1.15, desat: 0.4, darken: 0.15, hail: true, hideBodies: true },
    windy:    { label: "Windy",         note: "modifier: fast clouds, slanted rain", pills: 2, tone: "white", size: 1, wind: true },
    rainwind: { label: "Rain + wind",   note: "the modifier on rain", pills: 3, tone: "medium", size: 1.05, desat: 0.4, darken: 0.1, rain: [55, 9, 1.2], wind: true, hideBodies: true },
    heat:     { label: "Heat",          note: "≥ 35 °C; big sun, shimmer", heat: true },
  },
  clouds: {
    // A cloud is the stacked pair from the first widget mockup: a base pill with a smaller pill on top.
    ratio: 0.27,        // base pill height ÷ width (the mockup's cloud is about 3.8 : 1)
    topWidth: 0.62,     // top pill width, share of the base pill; it has the same height ÷ width ratio
    topRise: 0.6,       // how much of the top pill shows above the base pill, share of its height
    baseOpacity: 0.8,   // the base pill is a little more transparent than the top pill, so you see both
    minGap: 0.08,       // clouds in one sky are never at the same height: at least this far apart (share of H)
    width: 0.2,         // far cloud width (share of W)
    widthNear: 0.12,    // extra width for the nearest cloud
    height: 0.085,      // overcast: far band height (share of H)
    heightNear: 0.05,   // overcast: extra height for the nearest band
    y: 0.5,             // where the far pills sit (share of H)
    depth: 0.16,        // how much higher the near pill sits
    minY: 0.37,         // never above this line, so pills stay below the time
    farOpacity: 0.62,   // opacity of the farthest pill (nearest is 1)
    speed: 3,           // px per second, right to left; far clouds move slower
    windSpeed: 28,      // px per second in wind
    sunGap: 30,         // clearance between a pill and the sun or moon
    tuck: 0.42,         // cloudy: how far the near pill reaches left of the sun (share of its width)
    nightGrey: "#2A3150",
    dayGrey: "#6E7684",
  },
  bodies: { sun: "#FFE68F", sunGolden: "#FFD08A", sunHeat: "#FFF7E0", sunR: 12, glow: 0.18, moon: "#E9ECF5", stars: 24, starBright: 0.75 },
  precip: { rainOpacity: 0.55, rainWidth: 1, snowOpacity: 0.88, slant: 0.12, windSlant: 0.55, quiet: 0.1 },
  fog: { mistHaze: 0.18, fogHaze: 0.4, mistBand: 0.55, fogBand: 0.75, fogFront: 0.75, blur: 3.5, sunDim: 0.5, dayColour: "#F4F2F2", nightColour: "#5A6282" },
  thunder: { bolt: "#FFDD5C", glow: "#FFD54A", boltScale: 0.55, flash: 0.4 },
  hail: { count: 16, size: 1.8, resting: 8, edge: "#A9BCD4" },
  heat: { shimmer: 0.55, haze: 0.3 },
  snowGround: { day: "#DCE4EC", night: "#7D86A0" },
  glaze: "#CFE8FF",
};

const LIGHT_META = {
  day: { label: "Day", time: "12:40" }, golden: { label: "Golden hour", time: "18:10" },
  twilight: { label: "Twilight", time: "06:55" }, night: { label: "Night", time: "23:40" },
};
const COLS = ["day", "golden", "twilight", "night"];
const LANDS = [
  { id: "hills", label: "Hills", note: "default" },
  { id: "mountains", label: "Mountains", note: "elevation, relief" },
  { id: "coast", label: "Coast", note: "near the sea" },
  { id: "flat", label: "Flat land", note: "low, open" },
  { id: "dunes", label: "Desert", note: "arid climate" },
  { id: "city", label: "City", note: "large population" },
];

// The live values. The sheet uses the defaults; the tuner changes P and re-renders.
let P = JSON.parse(JSON.stringify(SKY_DEFAULTS));
const weatherList = () => Object.entries(P.weather).map(([id, w]) => ({ id, ...w }));

const hex = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16));
const toHex = c => "#" + c.map(v => Math.max(0, Math.min(255, Math.round(v))).toString(16).padStart(2, "0")).join("");
const mix = (a, b, t) => toHex(hex(a).map((v, i) => v + (hex(b)[i] - v) * t));
const desat = (c, t) => { const [r, g, b] = hex(c); const l = 0.3 * r + 0.59 * g + 0.11 * b; return toHex([r, g, b].map(v => v + (l - v) * t)); };
const darken = (c, t) => mix(c, "#000000", t);
const lighten = (c, t) => mix(c, "#FFFFFF", t);
function rng(seed) { return () => { seed |= 0; seed = seed + 0x6D2B79F5 | 0; let t = Math.imul(seed ^ seed >>> 15, 1 | seed); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }

function sky(light, w, seed, land = "hills") {
  const L = P.lights[light], C = P.clouds, B = P.bodies, Q = P.precip, F = P.fog;
  const r = rng(seed), out = [], night = light === "night";
  let [top, mid, bot] = L.stops;
  const adj = c => { if (w.desat) c = desat(c, w.desat); if (w.darken) c = darken(c, w.darken); return c; };
  top = adj(top); mid = adj(mid); bot = adj(bot);
  if (w.heat) { bot = lighten(bot, 0.35); mid = lighten(mid, 0.15); }
  if (w.snowGround) bot = lighten(bot, 0.1);
  if (w.fog) { const haze = night ? "#3A4060" : "#E8E6E6", t = w.fog > 1 ? F.fogHaze : F.mistHaze; top = mix(top, haze, t); mid = mix(mid, haze, t); bot = mix(bot, haze, t * 1.4); }
  if (w.heat && !night) bot = mix(bot, "#FFE2B0", P.heat.haze);
  out.push(`<defs><linearGradient id="g${seed}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${top}"/><stop offset="0.55" stop-color="${mid}"/><stop offset="1" stop-color="${bot}"/></linearGradient>
    <clipPath id="c${seed}"><rect width="${W}" height="${H}" rx="18"/></clipPath></defs>`);
  out.push(`<g clip-path="url(#c${seed})"><rect width="${W}" height="${H}" fill="url(#g${seed})"/>`);

  // Stars, twinkling.
  if (night && !w.hideBodies && (w.pills || 0) <= 2 && !w.fog) for (let i = 0; i < B.stars; i++)
    out.push(`<circle cx="${(r() * W).toFixed(1)}" cy="${(r() * H * 0.7).toFixed(1)}" r="${(0.5 + r() * 0.9).toFixed(2)}" fill="#fff" opacity="0.6"><animate attributeName="opacity" values="${(0.25 + r() * 0.2).toFixed(2)};${(B.starBright + r() * 0.25).toFixed(2)};${(0.25 + r() * 0.2).toFixed(2)}" dur="${(2.5 + r() * 3.5).toFixed(1)}s" begin="-${(r() * 6).toFixed(1)}s" repeatCount="indefinite"/></circle>`);
  // Sun / moon
  const bx = W * (light === "day" ? 0.56 : light === "golden" ? 0.72 : light === "twilight" ? 0.3 : 0.62);
  const by = H * (light === "day" ? 0.36 : light === "golden" ? 0.62 : light === "twilight" ? 0.74 : 0.34);
  if (!w.hideBodies) {
    out.push(`<g opacity="${w.fog > 1 ? F.sunDim : 1}">`);
    if (night) out.push(`<circle cx="${bx}" cy="${by}" r="11" fill="${B.moon}"/><circle cx="${bx + 5}" cy="${by - 3}" r="10" fill="${mid}"/>`);
    else if (light !== "twilight" || w.heat) {
      const sunC = w.heat ? B.sunHeat : light === "golden" ? B.sunGolden : B.sun;
      if (w.heat) [34, 26, 19].forEach((rr, i) => out.push(`<circle cx="${bx}" cy="${by}" r="${rr}" fill="#FFFFFF" opacity="${0.08 + i * 0.06}"/>`));
      else out.push(`<circle cx="${bx}" cy="${by}" r="19" fill="#FFFFFF" opacity="${B.glow}"/>`);
      out.push(`<circle cx="${bx}" cy="${by}" r="${w.heat ? B.sunR + 3 : B.sunR}" fill="${sunC}"/>`);
    }
    out.push(`</g>`);
  }

  // Precipitation: falls from the top, behind the clouds and the text. Two soft quiet zones around the time
  // and the temperature drop it to a fraction of its strength (precip.quiet); elsewhere it is full. Speed and
  // density come from the weather; wind slants it.
  const slant = w.wind ? Q.windSlant : Q.slant, quiet = toHex([0, 0, 0].map(() => Q.quiet * 255));
  out.push(`<defs><filter id="qb${seed}" x="-20%" y="-50%" width="140%" height="200%"><feGaussianBlur stdDeviation="6"/></filter><mask id="p${seed}"><rect width="${W}" height="${H}" fill="#fff"/><g filter="url(#qb${seed})" fill="${quiet}"><rect x="8" y="8" width="100" height="40" rx="12"/><rect x="${W - 64}" y="12" width="56" height="30" rx="12"/></g></mask></defs><g mask="url(#p${seed})">`);
  if (w.rain) {
    const [count, len, secs] = w.rain;
    for (let i = 0; i < count; i++) {
      const x = r() * (W + 60) - 10, y = r() * H;
      out.push(`<line x1="${x.toFixed(1)}" y1="${(y - H).toFixed(1)}" x2="${(x - slant * len).toFixed(1)}" y2="${(y - H + len).toFixed(1)}" stroke="#FFFFFF" stroke-width="${Q.rainWidth}" stroke-linecap="round" opacity="${Q.rainOpacity}">`
        + `<animateTransform attributeName="transform" type="translate" values="0 0;${(-slant * H).toFixed(1)} ${H}" dur="${secs}s" begin="-${(r() * secs).toFixed(2)}s" repeatCount="indefinite"/></line>`);
    }
  }
  if (w.snow) {
    const [count, secs] = w.snow;
    for (let i = 0; i < count; i++) {
      const x = r() * (W + 40), y = r() * H, sway = 6 + r() * 6;
      out.push(`<circle cx="${x.toFixed(1)}" cy="${(y - H).toFixed(1)}" r="${((w.flake || 0.9) + r() * 1.2).toFixed(2)}" fill="#FFFFFF" opacity="${Q.snowOpacity}">`
        + `<animateTransform attributeName="transform" type="translate" values="0 0;${sway.toFixed(1)} ${H / 2};0 ${H}" dur="${secs}s" begin="-${(r() * secs).toFixed(2)}s" repeatCount="indefinite"/></circle>`);
    }
  }
  if (w.hail) for (let i = 0; i < P.hail.count; i++) {
    const x = r() * W, rr = P.hail.size + r() * 1.2, secs = 0.7 + r() * 0.3;
    out.push(`<circle cx="${x.toFixed(1)}" cy="0" r="${rr.toFixed(2)}" fill="#F4F7FF" stroke="${P.hail.edge}" stroke-width="0.8">`
      + `<animate attributeName="cy" values="0;${(H * 0.86).toFixed(1)};${(H * 0.8).toFixed(1)};${(H * 0.86).toFixed(1)}" keyTimes="0;0.7;0.85;1" dur="${secs.toFixed(2)}s" begin="-${(r() * secs).toFixed(2)}s" repeatCount="indefinite"/></circle>`);
  }

  out.push(`</g>`);

  // Clouds: the stacked pair from the first widget mockup (overcast: long bands; wind: long thin streaks).
  // Far clouds are smaller, lower and fainter. They stay below the time (clouds.minY) and above the hills, and
  // never graze the sun or moon: they keep clear of it, or (cloudy) the near cloud covers its lower half on purpose.
  // Motion: every cloud glides from right to left without stopping, leaves on the left and comes back in on the
  // right; far clouds move slower. The still frame (widgets, the sheet PNG at 2.6 s) shows the laid-out position.
  const STILL = 2.6;
  const bodyShown = !w.hideBodies && (night || light !== "twilight" || w.heat);
  const pillOut = []; let near = null, boltOut = "";
  if (w.pills) {
    let c = mix(L.white, night ? C.nightGrey : C.dayGrey, P.tone[w.tone]);
    if (w.desat) c = desat(c, w.desat * 0.5);
    const n = Math.max(1, Math.min(3, Math.round(w.pills)));
    const slots = [0.06, 0.56, 0.32].slice(0, n).sort(() => r() - 0.5), k = w.size || 1, gap = C.sunGap;
    const stacked = !w.wide && !w.wind, cl = [];
    for (let i = 0; i < n; i++) {
      const d = n === 1 ? 1 : i / (n - 1);                 // 0 = far, 1 = near
      let bw, h;
      if (w.wide) { bw = W * (0.48 + r() * 0.14) * k; h = H * (C.height + d * C.heightNear) * Math.sqrt(k); }
      else if (w.wind) { bw = W * (C.width + d * C.widthNear + r() * 0.06) * k * 1.5; h = H * (0.06 + d * 0.03) * Math.sqrt(k); }
      else { bw = W * (C.width + d * C.widthNear + r() * 0.06) * k; h = bw * C.ratio; }
      const tOff = 0.1 + r() * 0.14, tW = C.topWidth + (r() - 0.5) * 0.08, th = bw * tW * C.ratio;
      const rise = stacked ? th * C.topRise : 0;
      const y = Math.max(H * (C.y - d * C.depth) + (r() - 0.5) * H * 0.03, H * C.minY + rise);
      const x = w.wide ? W * (i % 2 ? 0.38 : -0.08) + (r() - 0.5) * W * 0.1 : W * slots[i] + (r() - 0.5) * W * 0.06;
      cl.push({ d, bw, h, th, tOff, tW, rise, x, y, tuck: bodyShown && w.tuck && d === 1 });
    }
    // Cloudy: the near cloud covers the lower half of the sun on purpose; its top pill sits right of the sun.
    for (const q of cl) if (q.tuck) { q.x = bx - q.bw * C.tuck; q.y = Math.max(by - q.h * 0.1, H * C.minY + q.rise); q.tOff = (bx + 14 - q.x) / q.bw; q.tW = Math.max(0.25, Math.min(C.topWidth, 0.96 - q.tOff)); q.th = q.bw * q.tW * C.ratio; q.rise = q.th * C.topRise; q.y = Math.max(by - q.h * 0.1, H * C.minY + q.rise); }
    // Never two clouds at the same height: the near (and tucked) cloud keeps its place, the others move.
    const placed = [], sep = H * C.minGap;
    for (const q of [...cl].sort((p, o) => o.d - p.d)) {
      const lo = H * C.minY + q.rise, hi = H * 0.72 - q.h;
      for (let t = 0; t < 4 && !q.tuck; t++) {
        const hit = placed.find(u => Math.abs(u - q.y) < sep);
        if (hit === undefined) break;
        if (hit + sep <= hi) q.y = hit + sep; else if (hit - sep >= lo) q.y = hit - sep; else break;
      }
      placed.push(q.y);
      // Keep clear of the sun or moon.
      if (bodyShown && !q.tuck && q.x < bx + gap && q.x + q.bw > bx - gap && q.y - q.rise < by + gap - 4 && q.y + q.h > by - gap + 4)
        q.x = q.x + q.bw / 2 < bx ? bx - gap - 2 - q.bw : bx + gap + 2;
    }
    for (const [ci, { d, bw, h, th, tOff, tW, rise, x, y }] of cl.entries()) {
      let shape = "", bolt = "";
      // Thunder: one simple bolt with softened corners, in front of the nearest cloud and the land, travelling with the cloud.
      if (w.flash && d === 1) {
        const T = P.thunder, path = `M 6 0 L 22 0 L 13 19 L 26 19 L 1 58 L 7 31 L -5 31 Z`;
        bolt = `<defs><filter id="bg${seed}" x="-100%" y="-50%" width="300%" height="200%"><feGaussianBlur stdDeviation="4"/></filter></defs>`
          + `<g transform="translate(${(x + bw * 0.58).toFixed(1)} ${(y + h * 0.55).toFixed(1)}) scale(${T.boltScale})" opacity="0"><animate attributeName="opacity" values="0;0;1;0.3;1;0;0" keyTimes="0;0.4;0.42;0.45;0.47;0.55;1" dur="6s" repeatCount="indefinite"/>`
          + `<path d="${path}" fill="${T.glow}" filter="url(#bg${seed})" opacity="0.8"/>`
          + `<path d="${path}" fill="${T.bolt}" stroke="${T.bolt}" stroke-width="2" stroke-linejoin="round"/></g>`;
      }
      // The top pill sits behind the base pill: the part the base covers is masked out, so the base's edge
      // runs across it (same colour, so otherwise the overlap would read as one bright shape in front).
      if (stacked) shape += `<mask id="tm${seed}_${ci}" maskUnits="userSpaceOnUse" x="-${W}" y="0" width="${3 * W}" height="${H}"><rect x="-${W}" width="${3 * W}" height="${H}" fill="#fff"/><rect x="${(x + 0.6).toFixed(1)}" y="${(y + 0.6).toFixed(1)}" width="${(bw - 1.2).toFixed(1)}" height="${(h - 1.2).toFixed(1)}" rx="${(h / 2 - 0.6).toFixed(1)}" fill="#000"/></mask>`;
      if (stacked) shape += `<rect mask="url(#tm${seed}_${ci})" x="${(x + bw * tOff).toFixed(1)}" y="${(y - rise).toFixed(1)}" width="${(bw * tW).toFixed(1)}" height="${th.toFixed(1)}" rx="${(th / 2).toFixed(1)}" fill="${c}"/>`;
      shape += `<rect x="${x.toFixed(1)}" y="${y.toFixed(1)}" width="${bw.toFixed(1)}" height="${h.toFixed(1)}" rx="${(h / 2).toFixed(1)}" fill="${c}"${stacked ? ` fill-opacity="${C.baseOpacity}"` : ""}/>`;
      if (d === 1) near = { x, y, bw, h };
      // Glide: left until fully out, jump to just past the right edge, glide back to the laid-out spot.
      const m = 10, left = x + bw + m, D = W + bw + 2 * m, t1 = (left / D).toFixed(4);
      const speed = (w.wind ? C.windSpeed : C.speed) * (w.speed ?? 1) * (0.55 + 0.45 * d), dur = D / Math.max(0.05, speed);
      const glide = `<animateTransform attributeName="transform" type="translate" values="0 0;${(-left).toFixed(1)} 0;${(W + m - x).toFixed(1)} 0;0 0" keyTimes="0;${t1};${t1};1" dur="${dur.toFixed(1)}s" begin="${(STILL - dur).toFixed(2)}s" repeatCount="indefinite"/>`;
      pillOut.push(`<g opacity="${(C.farOpacity + d * (1 - C.farOpacity)).toFixed(2)}">${shape}${glide}</g>`);
      if (bolt) boltOut = `<g>${bolt}${glide}</g>`;
    }
  }
  const T = P.thunder;
  out.push(pillOut.join(""));
  if (w.flash) out.push(`<rect width="${W}" height="${H}" fill="#E6E2FF" opacity="0"><animate attributeName="opacity" values="0;0;${T.flash};${(T.flash / 4).toFixed(2)};${(T.flash * 0.75).toFixed(2)};0;0" keyTimes="0;0.4;0.42;0.45;0.47;0.55;1" dur="6s" repeatCount="indefinite"/></rect>`);

  // Fog and mist (Daan): long soft bands. Mist: thin bands, the sun stays clear. Fog: a hazy sky, thick bands over the land, a pale sun.
  const fogC = night ? F.nightColour : mix(F.dayColour, L.white, 0.4);
  const band = (y, hh, op, dx, dur) => `<rect x="-40" y="${(H * y).toFixed(1)}" width="${W + 80}" height="${(H * hh).toFixed(1)}" rx="${(H * hh / 2).toFixed(1)}" fill="${fogC}" opacity="${op}" filter="url(#fb${seed})"><animateTransform attributeName="transform" type="translate" values="0 0;${dx} 0;0 0" dur="${dur}s" repeatCount="indefinite"/></rect>`;
  if (w.fog) out.push(`<defs><filter id="fb${seed}" x="-10%" y="-100%" width="120%" height="300%"><feGaussianBlur stdDeviation="${F.blur}"/></filter></defs>`);
  if (w.fog === 1) out.push(band(0.6, 0.09, F.mistBand, -14, 30), band(0.71, 0.06, (F.mistBand * 0.82).toFixed(2), 10, 36));
  if (w.fog > 1) out.push(band(0.5, 0.12, (F.fogBand * 0.8).toFixed(2), -12, 32), band(0.63, 0.14, F.fogBand, 10, 38));

  // Ground
  let g = L.ground;
  if (w.desat) g = desat(g, w.desat * 0.7);
  if (w.snowGround) g = night ? P.snowGround.night : light === "day" ? P.snowGround.day : mix("#E8E2E4", L.stops[2], 0.3);
  const far = mix(g, bot, 0.5);
  out.push(ground(land, g, far, light, r));
  if (w.fog === 1) out.push(band(0.84, 0.08, (F.mistBand * 0.9).toFixed(2), 8, 34));
  if (w.fog > 1) out.push(band(0.78, 0.18, F.fogFront, 8, 34));
  if (w.glaze) out.push(`<path d="M 0 ${H * 0.86} C ${W * 0.25} ${H * 0.765} ${W * 0.75} ${H * 0.765} ${W} ${H * 0.86}" stroke="${P.glaze}" stroke-width="2" fill="none" opacity="0.8"/>`);
  if (w.hail) for (let i = 0; i < P.hail.resting; i++) { const t = 0.04 + i * (1 / P.hail.resting) + (r() - 0.5) * 0.04; out.push(`<circle cx="${(W * t).toFixed(1)}" cy="${(H * (0.86 - 0.285 * t * (1 - t)) + 2.5).toFixed(1)}" r="${(1.6 + r() * 0.8).toFixed(2)}" fill="#F4F7FF" stroke="${P.hail.edge}" stroke-width="0.6"/>`); }
  // Heat: three clear shimmer lines over the land.
  if (w.heat) for (let i = 0; i < 3; i++) { const y = H * (0.69 + i * 0.035); out.push(`<path d="M 10 ${y} q 15 -3 30 0 t 30 0 t 30 0 t 30 0 t 30 0 t 30 0 t 30 0 t 30 0 t 30 0" stroke="#FFFFFF" stroke-width="1.3" stroke-linecap="round" fill="none" opacity="${Math.max(0, P.heat.shimmer - i * 0.13).toFixed(2)}"><animateTransform attributeName="transform" type="translate" values="0 0;-15 0;0 0" dur="4s" repeatCount="indefinite"/></path>`); }

  out.push(boltOut);

  // Time and temperature, to check legibility
  out.push(`<text x="16" y="38" font-size="28" font-weight="300" fill="#fff" style="paint-order:stroke" stroke="rgba(0,0,0,.12)" stroke-width="2">${LIGHT_META[light].time}</text>`);
  out.push(`<text x="${W - 16}" y="34" font-size="17" text-anchor="end" fill="#fff" style="paint-order:stroke" stroke="rgba(0,0,0,.12)" stroke-width="2">${w.heat ? "38°" : w.snowGround || w.id === "freezing" || w.id === "sleet" ? "−1°" : "14°"}</text>`);
  out.push(`</g>`);
  return `<svg width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" xmlns="http://www.w3.org/2000/svg">${out.join("")}</svg>`;
}

function ground(land, g, far, light, r) {
  const night = light === "night";
  switch (land) {
    case "mountains":
      return `<path d="M 0 ${H * 0.78} L ${W * 0.16} ${H * 0.52} L ${W * 0.27} ${H * 0.66} L ${W * 0.42} ${H * 0.44} L ${W * 0.6} ${H * 0.7} L ${W * 0.75} ${H * 0.5} L ${W} ${H * 0.72} L ${W} ${H} L 0 ${H} Z" fill="${far}"/>`
        + `<path d="M ${W * 0.42} ${H * 0.44} L ${W * 0.385} ${H * 0.49} L ${W * 0.42} ${H * 0.475} L ${W * 0.455} ${H * 0.49} Z" fill="#FFFFFF" opacity="0.6"/>`
        + `<path d="M 0 ${H * 0.86} L ${W * 0.22} ${H * 0.72} L ${W * 0.4} ${H * 0.82} L ${W * 0.62} ${H * 0.7} L ${W * 0.86} ${H * 0.84} L ${W} ${H * 0.8} L ${W} ${H} L 0 ${H} Z" fill="${g}"/>`;
    case "coast": {
      const sea = mix(far, night ? "#1B2A4A" : "#2D5C86", 0.35);
      let s = `<path d="M ${W * 0.62} ${H * 0.8} C ${W * 0.72} ${H * 0.68} ${W * 0.9} ${H * 0.66} ${W} ${H * 0.7} L ${W} ${H * 0.82} Z" fill="${far}"/>`
        + `<rect y="${H * 0.8}" width="${W}" height="${H * 0.2}" fill="${sea}"/>`;
      for (let i = 0; i < 9; i++) { const x = r() * W, y = H * (0.83 + r() * 0.14); s += `<line x1="${x.toFixed(1)}" y1="${y.toFixed(1)}" x2="${(x + 8 + r() * 14).toFixed(1)}" y2="${y.toFixed(1)}" stroke="#FFFFFF" stroke-width="1" opacity="${night ? 0.25 : 0.45}"/>`; }
      return s + `<path d="M 0 ${H * 0.9} C ${W * 0.12} ${H * 0.86} ${W * 0.26} ${H * 0.88} ${W * 0.34} ${H} L 0 ${H} Z" fill="${g}"/>`;
    }
    case "flat": {
      let s = "";
      for (let x = -4; x < W; x += 7 + r() * 6) s += `<ellipse cx="${x.toFixed(1)}" cy="${H * 0.83}" rx="${(4 + r() * 4).toFixed(1)}" ry="${(3 + r() * 4).toFixed(1)}" fill="${far}"/>`;
      return s + `<rect y="${H * 0.83}" width="${W}" height="${H * 0.17}" fill="${far}"/><rect y="${H * 0.86}" width="${W}" height="${H * 0.14}" fill="${g}"/>`;
    }
    case "dunes": {
      const sand = mix(g, night ? "#3B3446" : "#C79A5B", 0.6), sandFar = mix(sand, far, 0.45);
      return `<path d="M 0 ${H * 0.8} C ${W * 0.2} ${H * 0.7} ${W * 0.38} ${H * 0.74} ${W * 0.55} ${H * 0.8} C ${W * 0.7} ${H * 0.72} ${W * 0.88} ${H * 0.7} ${W} ${H * 0.76} L ${W} ${H} L 0 ${H} Z" fill="${sandFar}"/>`
        + `<path d="M 0 ${H * 0.92} C ${W * 0.3} ${H * 0.78} ${W * 0.5} ${H * 0.8} ${W * 0.72} ${H * 0.9} C ${W * 0.84} ${H * 0.86} ${W * 0.94} ${H * 0.86} ${W} ${H * 0.88} L ${W} ${H} L 0 ${H} Z" fill="${sand}"/>`;
    }
    case "city": {
      g = desat(mix(g, night ? "#141826" : "#3C4658", 0.7), 0.5); far = mix(g, far, 0.55);
      let s = "", x = -2;
      while (x < W) { const bw = 10 + r() * 16, bh = H * (0.08 + r() * 0.14); s += `<rect x="${x.toFixed(1)}" y="${(H * 0.84 - bh).toFixed(1)}" width="${bw.toFixed(1)}" height="${(bh + 2).toFixed(1)}" fill="${far}"/>`; x += bw + 1; }
      x = -4;
      while (x < W) {
        const bw = 14 + r() * 20, bh = H * (0.04 + r() * 0.09), y = H * 0.9 - bh;
        s += `<rect x="${x.toFixed(1)}" y="${y.toFixed(1)}" width="${bw.toFixed(1)}" height="${(bh + H * 0.1).toFixed(1)}" fill="${g}"/>`;
        if (night || light === "twilight") for (let k = 0; k < 4; k++) if (r() < 0.55) s += `<rect x="${(x + 3 + r() * (bw - 6)).toFixed(1)}" y="${(y + 3 + r() * (bh - 4)).toFixed(1)}" width="2" height="2" fill="#FFD98A" opacity="0.85"/>`;
        x += bw + 2;
      }
      return s;
    }
    default:
      // Hills, with a lighter far ridge for depth (as in the Daan example).
      return `<path d="M 0 ${H * 0.8} C ${W * 0.3} ${H * 0.72} ${W * 0.55} ${H * 0.76} ${W} ${H * 0.74} L ${W} ${H} L 0 ${H} Z" fill="${far}" opacity="0.55"/>`
        + `<path d="M 0 ${H * 0.86} C ${W * 0.25} ${H * 0.765} ${W * 0.75} ${H * 0.765} ${W} ${H * 0.86} L ${W} ${H} L 0 ${H} Z" fill="${g}"/>`;
  }
}

// One table: a row per item, a column per light.
function skyTable(rows, rowLabel, cell) {
  const head = `<tr><th></th>${COLS.map(c => `<th>${LIGHT_META[c].label}</th>`).join("")}</tr>`;
  return `<table>${head}${rows.map((row, i) => `<tr><td class="label">${rowLabel(row)}</td>${COLS.map((c, j) => `<td>${cell(row, c, i * 10 + j + 1)}</td>`).join("")}</tr>`).join("")}</table>`;
}
