// Sky model: base palette by sun altitude, overlays, weather type and its colours, sun_x.
// Implements spec section 8 with the decisions in docs/sky-model.md. Pure and deterministic.
import { moonPhase, moonPosition } from "./moon.ts";
import { darken, desaturate, hexToOklab, lerpOklab, type Oklab, oklabToHex } from "./oklab.ts";
import { sunEvents, sunPosition } from "./sun.ts";

export type Overlay = "sun" | "moon" | "stars" | "clouds_light" | "clouds_heavy" | "rain" | "snow" | "fog" | "wind" | "storm";

/** Overlay order fixed by the sky-fixture.v1 contract. */
const OVERLAY_ORDER: readonly Overlay[] = ["sun", "moon", "stars", "clouds_light", "clouds_heavy", "rain", "snow", "fog", "wind", "storm"];

/** Spec 8.3: gust thresholds in km/h. Storm matches the storm moment (spec 6.3.1). */
export const WIND_GUST_KMH = 50;
export const STORM_GUST_KMH = 90;

/** The four lights of sky art v3 (docs/design/sky-v3). */
export type Light = "night" | "twilight" | "golden" | "day";

/** Weather types of sky art v3, decided from the inputs (spec 8.3). */
export type Weather =
  | "clear" | "partly" | "cloudy" | "overcast" | "fog" | "drizzle" | "rain" | "downpour" | "thunder"
  | "snow" | "blizzard" | "sleet" | "freezing" | "hail" | "windy" | "rainwind" | "storm" | "heat";

interface Band {
  light: Light;
  /** Altitude anchor in degrees. */
  anchor: number;
  stops: readonly [string, string, string];
  /** Ground colour (the `horizon` output). */
  ground: string;
  cloud: string;
  /** The grey rain clouds move towards. */
  grey: string;
  fog: string;
  snowGround: string;
}

// Sky art v3 palettes (decision 10). Colours are flat below -10 and above 20 degrees.
const BANDS: readonly Band[] = [
  { light: "night", anchor: -10, stops: ["#0C1127", "#151D3C", "#222B4E"], ground: "#070A18", cloud: "#46507A", grey: "#262D48", fog: "#5A6282", snowGround: "#7D86A0" },
  { light: "twilight", anchor: 0, stops: ["#5B6A90", "#9D8698", "#BE9B9C"], ground: "#3E4A63", cloud: "#ECE4EA", grey: "#7A7D93", fog: "#E9DFE2", snowGround: "#DBCDCE" },
  { light: "golden", anchor: 8, stops: ["#3F5E9C", "#C48A84", "#F3C493"], ground: "#4B3A44", cloud: "#FFF2E6", grey: "#857884", fog: "#E9DFE2", snowGround: "#EBD9CC" },
  { light: "day", anchor: 20, stops: ["#2069BC", "#4A96DD", "#8BC1EC"], ground: "#2C6A4C", cloud: "#F7FBFE", grey: "#7F8A9C", fog: "#F4F2F2", snowGround: "#DCE4EC" },
];

/** Colour adjustments per weather type (sky art v3). tone: share from the cloud colour towards the grey. */
interface Look {
  tone?: number;
  desat?: number;
  darken?: number;
  fog?: boolean;
  heat?: boolean;
  snowGround?: boolean;
}
const TONE = { white: 0, light: 0.3, medium: 0.55, dark: 0.8 };
const LOOKS: Record<Weather, Look> = {
  clear: {},
  partly: { tone: TONE.white },
  cloudy: { tone: TONE.white, desat: 0.12 },
  overcast: { tone: TONE.light, desat: 0.4 },
  fog: { desat: 0.3, fog: true },
  drizzle: { tone: TONE.light, desat: 0.3 },
  rain: { tone: TONE.medium, desat: 0.35, darken: 0.08 },
  downpour: { tone: TONE.medium, desat: 0.4, darken: 0.18 },
  thunder: { tone: TONE.dark, desat: 0.4, darken: 0.28 },
  snow: { tone: TONE.light, desat: 0.1, snowGround: true },
  blizzard: { tone: TONE.medium, desat: 0.45, snowGround: true },
  sleet: { tone: TONE.medium, desat: 0.4 },
  freezing: { tone: TONE.medium, desat: 0.45 },
  hail: { tone: TONE.dark, desat: 0.35, darken: 0.12 },
  windy: { tone: TONE.white },
  rainwind: { tone: TONE.medium, desat: 0.35, darken: 0.08 },
  storm: { tone: TONE.dark, desat: 0.45, darken: 0.25 },
  heat: { heat: true },
};
/** Fog haze: share of the fog colour mixed into the top, middle and bottom stop. */
const FOG_HAZE = [0.38 * 0.6, 0.38, 0.38 * 1.3] as const;
const HEAT_HAZE = 0.3;
export const HEAT_C = 35;

interface Palette {
  stops: [Oklab, Oklab, Oklab];
  ground: Oklab;
  cloud: Oklab;
  grey: Oklab;
  fog: Oklab;
  snowGround: Oklab;
}

const paletteOf = (b: Band): Palette => ({
  stops: [hexToOklab(b.stops[0]), hexToOklab(b.stops[1]), hexToOklab(b.stops[2])],
  ground: hexToOklab(b.ground),
  cloud: hexToOklab(b.cloud),
  grey: hexToOklab(b.grey),
  fog: hexToOklab(b.fog),
  snowGround: hexToOklab(b.snowGround),
});

/** Decision 3 (anchors changed by decision 10): flat outside the anchors, linear OKLab interpolation between neighbours. */
function basePalette(altitude: number): Palette {
  const first = BANDS[0] as Band;
  const last = BANDS[BANDS.length - 1] as Band;
  if (altitude <= first.anchor) return paletteOf(first);
  if (altitude >= last.anchor) return paletteOf(last);
  let i = 0;
  while (altitude > (BANDS[i + 1] as Band).anchor) i++;
  const lo = BANDS[i] as Band;
  const hi = BANDS[i + 1] as Band;
  const t = (altitude - lo.anchor) / (hi.anchor - lo.anchor);
  const a = paletteOf(lo);
  const b = paletteOf(hi);
  const l = (k: Exclude<keyof Palette, "stops">) => lerpOklab(a[k], b[k], t);
  return {
    stops: [lerpOklab(a.stops[0], b.stops[0], t), lerpOklab(a.stops[1], b.stops[1], t), lerpOklab(a.stops[2], b.stops[2], t)],
    ground: l("ground"), cloud: l("cloud"), grey: l("grey"), fog: l("fog"), snowGround: l("snowGround"),
  };
}

/** The light whose anchor is nearest; ties go to the lower one. */
export function lightAt(altitude: number): Light {
  let best = BANDS[0] as Band;
  for (const b of BANDS) if (Math.abs(altitude - b.anchor) < Math.abs(altitude - best.anchor)) best = b;
  return best.light;
}

const WHITE = hexToOklab("#FFFFFF");
const HEAT_GLOW = hexToOklab("#FFE2B0");

export interface SkyState {
  lat: number;
  /** Refraction-corrected sun altitude, degrees (unrounded). */
  sunAltitude: number;
  /** Degrees clockwise from north. */
  sunAzimuth: number;
  moonAltitude: number;
  /** Degrees clockwise from north. */
  moonAzimuth: number;
  cloudCover: number;
  precipMm: number;
  snowfallCm: number;
  wmoCode: number;
  /** Current gusts from place_file.now; 0 when missing (calm). */
  windGustKmh: number;
  /** Air temperature; null when unknown (no heat sky). */
  tempC?: number | null;
}

export interface SkyColours {
  gradient: [string, string, string];
  /** Ground colour. */
  horizon: string;
  weather: Weather;
  light: Light;
  /** Cloud colour, with the weather's tone. */
  cloud: string;
  /** The grey of the light: staircase back pills move towards it. */
  cloudGrey: string;
  /** Fog and mist band colour. */
  fog: string;
  overlays: Overlay[];
  /** null when the sun is not drawn. Unrounded. */
  sunX: number | null;
  /** null when the moon is not drawn. Unrounded. Same mapping as sunX. */
  moonX: number | null;
}

/** Decision 4: viewer faces the equator; clamp to 0-1. Used for the sun and the moon. */
function azimuthX(lat: number, azimuth: number): number {
  const raw = lat >= 0 ? (azimuth - 90) / 180 : ((azimuth - 270 + 360) % 360) / 180;
  return Math.min(1, Math.max(0, raw));
}

const RAIN_CODES = (c: number) => (c >= 51 && c <= 67) || (c >= 80 && c <= 82);

/** Decision 10: one weather type from the inputs, checked in this order. `overlays` holds rain, snow, fog, wind, storm. */
function weatherOf(s: SkyState, overlays: Set<Overlay>): Weather {
  const c = s.wmoCode;
  if (c >= 95 && c <= 99) return c === 96 || c === 99 ? "hail" : "thunder";
  if (overlays.has("storm")) return "storm";
  if (c === 56 || c === 57 || c === 66 || c === 67) return "freezing";
  if (overlays.has("snow")) {
    if (RAIN_CODES(c)) return "sleet";
    return c === 75 || c === 86 || overlays.has("wind") ? "blizzard" : "snow";
  }
  if (overlays.has("rain")) {
    if (c === 65 || c === 82 || s.precipMm >= 4) return "downpour";
    if (overlays.has("wind")) return "rainwind";
    return c >= 51 && c <= 55 ? "drizzle" : "rain";
  }
  if (overlays.has("fog")) return "fog";
  if (s.tempC != null && s.tempC >= HEAT_C && s.cloudCover < 70) return "heat";
  if (overlays.has("wind")) return "windy";
  if (s.cloudCover >= 90) return "overcast";
  if (s.cloudCover >= 70) return "cloudy";
  if (s.cloudCover >= 30) return "partly";
  return "clear";
}

/** Spec 8.3: overlays, then the weather type and its colours. */
export function skyFromState(s: SkyState): SkyColours {
  const base = basePalette(s.sunAltitude);
  const light = lightAt(s.sunAltitude);
  const overlays = new Set<Overlay>();

  if (s.cloudCover >= 70) overlays.add("clouds_heavy");
  if (s.cloudCover >= 30 && s.cloudCover < 70) overlays.add("clouds_light");
  if (s.precipMm >= 0.2 && s.snowfallCm === 0) overlays.add("rain");
  if (s.snowfallCm > 0) overlays.add("snow");
  if (s.wmoCode === 45 || s.wmoCode === 48) overlays.add("fog");
  // Decision 9: with a thunderstorm (WMO 95-99) any gust from the wind threshold up is only wind,
  // so the thunderstorm sky wins and only its rain slants.
  const thunder = s.wmoCode >= 95 && s.wmoCode <= 99;
  const storm = s.windGustKmh >= STORM_GUST_KMH && !thunder;
  if (storm) {
    // Storm clouds are heavy clouds: they replace light ones.
    overlays.delete("clouds_light");
    overlays.add("clouds_heavy");
    overlays.add("storm");
  } else if (s.windGustKmh >= WIND_GUST_KMH) overlays.add("wind");
  // Decision 7: heavy cloud (the clouds_heavy threshold) hides the sun and the moon; a storm too
  // (decision 9), and then the stars as well.
  if (s.sunAltitude < -6 && s.cloudCover < 40 && !storm) overlays.add("stars");
  const overcast = s.cloudCover >= 70 || storm;
  const sunDrawn = s.sunAltitude > 0 && !overcast;
  if (sunDrawn) overlays.add("sun");
  const moonDrawn = s.sunAltitude <= 0 && s.moonAltitude > 0 && !overcast;
  if (moonDrawn) overlays.add("moon");

  const weather = weatherOf(s, overlays);
  const look = LOOKS[weather];
  const adjust = (c: Oklab): Oklab => darken(desaturate(c, look.desat ?? 0), look.darken ?? 0);
  let [top, mid, bot] = base.stops.map(adjust) as [Oklab, Oklab, Oklab];
  if (look.fog) {
    top = lerpOklab(top, base.fog, FOG_HAZE[0]);
    mid = lerpOklab(mid, base.fog, FOG_HAZE[1]);
    bot = lerpOklab(bot, base.fog, FOG_HAZE[2]);
  }
  if (look.heat) {
    bot = lerpOklab(lerpOklab(bot, WHITE, 0.3), HEAT_GLOW, light === "night" ? 0 : HEAT_HAZE);
    mid = lerpOklab(mid, WHITE, 0.12);
  }
  const cloud = desaturate(lerpOklab(base.cloud, base.grey, look.tone ?? 0), (look.desat ?? 0) * 0.5);
  const ground = look.snowGround ? base.snowGround : desaturate(base.ground, (look.desat ?? 0) * 0.6);

  return {
    gradient: [oklabToHex(top), oklabToHex(mid), oklabToHex(bot)],
    horizon: oklabToHex(ground),
    weather,
    light,
    cloud: oklabToHex(cloud),
    cloudGrey: oklabToHex(base.grey),
    fog: oklabToHex(base.fog),
    overlays: OVERLAY_ORDER.filter((o) => overlays.has(o)),
    sunX: sunDrawn ? azimuthX(s.lat, s.sunAzimuth) : null,
    moonX: moonDrawn ? azimuthX(s.lat, s.moonAzimuth) : null,
  };
}

export interface SkyInputs {
  lat: number;
  lon: number;
  time_utc: string;
  cloud_cover: number;
  precip_mm: number;
  snowfall_cm: number;
  wmo_code: number;
  /** Optional: current gusts in km/h from place_file.now. Missing means calm. */
  wind_gust_kmh?: number;
  /** Optional: air temperature in °C. Missing means no heat sky. */
  temp_c?: number;
}

/** Exactly the `expected` object of sky-fixture.v1. */
export interface SkyExpected {
  sun_altitude_deg: number;
  sun_azimuth_deg: number;
  moon_altitude_deg: number;
  moon_azimuth_deg: number;
  moon_phase: number;
  gradient: [string, string, string];
  horizon: string;
  overlays: Overlay[];
  weather: Weather;
  light: Light;
  cloud: string;
  cloud_grey: string;
  fog: string;
  sun_x: number | null;
  moon_x: number | null;
  sunrise_utc: string | null;
  sunset_utc: string | null;
}

const round4 = (v: number): number => Math.round(v * 1e4) / 1e4;
const isoSeconds = (ms: number | null): string | null => (ms === null ? null : new Date(ms).toISOString().replace(".000Z", "Z"));

export function computeSky(inputs: SkyInputs): SkyExpected {
  const timeMs = Date.parse(inputs.time_utc);
  if (Number.isNaN(timeMs)) throw new Error(`invalid time_utc: ${inputs.time_utc}`);

  const sun = sunPosition(inputs.lat, inputs.lon, timeMs);
  const moon = moonPosition(inputs.lat, inputs.lon, timeMs);
  const events = sunEvents(inputs.lat, inputs.lon, timeMs);
  const sky = skyFromState({
    lat: inputs.lat,
    sunAltitude: sun.altitude,
    sunAzimuth: sun.azimuth,
    moonAltitude: moon.altitude,
    moonAzimuth: moon.azimuth,
    cloudCover: inputs.cloud_cover,
    precipMm: inputs.precip_mm,
    snowfallCm: inputs.snowfall_cm,
    wmoCode: inputs.wmo_code,
    windGustKmh: inputs.wind_gust_kmh ?? 0,
    tempC: inputs.temp_c ?? null,
  });

  return {
    sun_altitude_deg: round4(sun.altitude),
    sun_azimuth_deg: round4(sun.azimuth),
    moon_altitude_deg: round4(moon.altitude),
    moon_azimuth_deg: round4(moon.azimuth),
    moon_phase: round4(moonPhase(timeMs)),
    gradient: sky.gradient,
    horizon: sky.horizon,
    overlays: sky.overlays,
    weather: sky.weather,
    light: sky.light,
    cloud: sky.cloud,
    cloud_grey: sky.cloudGrey,
    fog: sky.fog,
    sun_x: sky.sunX === null ? null : round4(sky.sunX),
    moon_x: sky.moonX === null ? null : round4(sky.moonX),
    sunrise_utc: isoSeconds(events.sunrise),
    sunset_utc: isoSeconds(events.sunset),
  };
}
