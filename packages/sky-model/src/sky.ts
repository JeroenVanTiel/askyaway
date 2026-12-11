// Sky model: base gradient by sun altitude, weather modifiers, overlays, sun_x.
// Implements spec section 8 with the decisions in docs/sky-model.md. Pure and deterministic.
import { moonPhase, moonPosition } from "./moon.ts";
import { darken, desaturate, hexToOklab, lerpOklab, lighten, type Oklab, oklabToHex } from "./oklab.ts";
import { sunEvents, sunPosition } from "./sun.ts";

export type Overlay = "sun" | "moon" | "stars" | "clouds_light" | "clouds_heavy" | "rain" | "snow" | "fog" | "wind" | "storm";

/** Overlay order fixed by the sky-fixture.v1 contract. */
const OVERLAY_ORDER: readonly Overlay[] = ["sun", "moon", "stars", "clouds_light", "clouds_heavy", "rain", "snow", "fog", "wind", "storm"];

/** Spec 8.3: gust thresholds in km/h. Storm matches the storm moment (spec 6.3.1). */
export const WIND_GUST_KMH = 50;
export const STORM_GUST_KMH = 90;

interface Band {
  /** Altitude anchor in degrees (upper edge; day is anchored at 20). */
  anchor: number;
  stops: readonly [string, string, string];
  horizon: string;
}

const BANDS: readonly Band[] = [
  { anchor: -18, stops: ["#0A0F24", "#1A2346", "#2B3458"], horizon: "#171D36" }, // night
  { anchor: -6, stops: ["#1C2550", "#3F3F78", "#86658C"], horizon: "#282D49" }, // dusk
  { anchor: 0, stops: ["#51668F", "#B08E9A", "#F1C9A4"], horizon: "#414E68" }, // civil_twilight
  { anchor: 10, stops: ["#4E7DB8", "#E2A87A", "#F6D6A8"], horizon: "#414E68" }, // golden
  { anchor: 20, stops: ["#1B63B8", "#4E9BE0", "#B9DDF4"], horizon: "#466B69" }, // day
];

interface Palette {
  stops: [Oklab, Oklab, Oklab];
  horizon: Oklab;
}

const paletteOf = (b: Band): Palette => ({
  stops: [hexToOklab(b.stops[0]), hexToOklab(b.stops[1]), hexToOklab(b.stops[2])],
  horizon: hexToOklab(b.horizon),
});

/** Decision 3: flat outside -18..20, linear OKLab interpolation between neighbouring anchors. */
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
  return {
    stops: [lerpOklab(a.stops[0], b.stops[0], t), lerpOklab(a.stops[1], b.stops[1], t), lerpOklab(a.stops[2], b.stops[2], t)],
    horizon: lerpOklab(a.horizon, b.horizon, t),
  };
}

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
}

export interface SkyColours {
  gradient: [string, string, string];
  horizon: string;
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

/** Spec 8.3 modifiers in listed order, applied to a state whose sun/moon values are known. */
export function skyFromState(s: SkyState): SkyColours {
  const base = basePalette(s.sunAltitude);
  let { stops, horizon } = base;
  const overlays = new Set<Overlay>();

  if (s.cloudCover >= 70) {
    stops = [desaturate(stops[0]), desaturate(stops[1]), desaturate(stops[2])];
    horizon = desaturate(horizon);
    overlays.add("clouds_heavy");
  }
  if (s.cloudCover >= 30 && s.cloudCover < 70) overlays.add("clouds_light");
  if (s.precipMm >= 0.2 && s.snowfallCm === 0) {
    stops = [darken(stops[0]), darken(stops[1]), darken(stops[2])];
    horizon = darken(horizon);
    overlays.add("rain");
  }
  if (s.snowfallCm > 0) {
    stops = [stops[0], stops[1], lighten(stops[2])]; // the horizon is not lightened
    overlays.add("snow");
  }
  if (s.wmoCode === 45 || s.wmoCode === 48) overlays.add("fog");
  // Decision 9: with a thunderstorm (WMO 95-99) any gust from the wind threshold up is only wind,
  // so the thunderstorm sky wins and only its rain slants.
  const thunder = s.wmoCode >= 95 && s.wmoCode <= 99;
  const storm = s.windGustKmh >= STORM_GUST_KMH && !thunder;
  if (storm) {
    // Storm clouds are heavy clouds: they replace light ones. Colours are not changed.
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

  return {
    gradient: [oklabToHex(stops[0]), oklabToHex(stops[1]), oklabToHex(stops[2])],
    horizon: oklabToHex(horizon),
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
    sun_x: sky.sunX === null ? null : round4(sky.sunX),
    moon_x: sky.moonX === null ? null : round4(sky.moonX),
    sunrise_utc: isoSeconds(events.sunrise),
    sunset_utc: isoSeconds(events.sunset),
  };
}
