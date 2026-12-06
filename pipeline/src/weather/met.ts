import { sunPosition } from "@meanwhile/sky-model";
import { HOURLY_COUNT, round, type Place, type Weather, type WeatherHour } from "./types.ts";

export const DEFAULT_MET_USER_AGENT = "Meanwhile/0.1 (+https://example.invalid/contact)";

export function metUrl(place: Place): string {
  return `https://api.met.no/weatherapi/locationforecast/2.0/compact?lat=${place.lat}&lon=${place.lon}`;
}

/**
 * MET symbol_code to WMO code, using the codes Open-Meteo emits so clients see one vocabulary.
 * Sleet has no code in that set: it maps to freezing rain (66 light, 67 otherwise).
 */
export function symbolToWmo(symbol: string): number {
  const s = symbol.replace(/_(day|night|polartwilight)$/, "");
  if (s.includes("thunder")) return 95;
  if (s === "clearsky") return 0;
  if (s === "fair") return 1;
  if (s === "partlycloudy") return 2;
  if (s === "cloudy") return 3;
  if (s === "fog") return 45;
  // MET misspells some thunder symbols with "lightss"; thunder is handled above, the rest is regular.
  const m = /^(light|heavy)?(rain|sleet|snow)(showers)?$/.exec(s);
  if (!m) throw new Error(`met-norway: unknown symbol_code ${symbol}`);
  const [, strength, kind, showers] = m;
  const band = strength === "light" ? 0 : strength === "heavy" ? 2 : 1;
  if (kind === "rain") return showers ? [80, 81, 82][band]! : [61, 63, 65][band]!;
  if (kind === "sleet") return band === 0 ? 66 : 67;
  return showers ? (band === 2 ? 86 : 85) : [71, 73, 75][band]!;
}

const isSnow = (wmo: number): boolean => (wmo >= 71 && wmo <= 77) || wmo === 85 || wmo === 86;

/** MET reports precipitation as water; snowfall_cm assumes the usual 10:1 snow-to-water ratio. */
const snowfallCm = (wmo: number, precipMm: number): number => (isSnow(wmo) ? round(precipMm, 2) : 0);

interface MetStep {
  time: string;
  data: {
    instant: { details: { air_temperature: number; cloud_area_fraction: number } };
    next_1_hours?: { summary: { symbol_code: string }; details: { precipitation_amount: number } };
  };
}

export function parseMet(raw: unknown, place: Place): Weather {
  const series = (raw as { properties?: { timeseries?: MetStep[] } })?.properties?.timeseries;
  if (!Array.isArray(series)) throw new Error("met-norway: unexpected response shape");

  const hourly: WeatherHour[] = [];
  for (const step of series) {
    const next = step.data?.next_1_hours;
    if (!next) break; // the feed turns 6-hourly after about 60 hours; we only need 48
    const wmo = symbolToWmo(next.summary.symbol_code);
    const precip = round(next.details.precipitation_amount, 2);
    hourly.push({
      t: step.time,
      temp_c: step.data.instant.details.air_temperature,
      wmo_code: wmo,
      cloud_cover: Math.round(step.data.instant.details.cloud_area_fraction),
      precip_mm: precip,
      snowfall_cm: snowfallCm(wmo, precip),
    });
    if (hourly.length === HOURLY_COUNT) break;
  }
  if (hourly.length < HOURLY_COUNT) throw new Error("met-norway: fewer than 48 hourly entries");

  const first = hourly[0]!;
  return {
    source: "met-norway",
    now: {
      temp_c: first.temp_c,
      wmo_code: first.wmo_code,
      cloud_cover: first.cloud_cover,
      precip_mm: first.precip_mm,
      snowfall_cm: first.snowfall_cm,
      // MET has no is_day flag: the sky-model sun position (refraction-corrected) decides.
      is_day: sunPosition(place.lat, place.lon, Date.parse(first.t)).altitude > 0,
    },
    hourly,
  };
}
