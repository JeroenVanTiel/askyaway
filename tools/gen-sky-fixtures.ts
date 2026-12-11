// Generates the 12 sky test vectors required by spec 8.4, plus the wind and storm cases of spec 0.2.5,
// into /fixtures/sky.
// Inputs are fixed (chosen so each case exercises its named condition, see the description of
// each case); `expected` always comes from the TypeScript reference in packages/sky-model.
// Usage:
//   npx tsx tools/gen-sky-fixtures.ts           write the files
//   npx tsx tools/gen-sky-fixtures.ts --check   fail if the files on disk differ (CI)
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { computeSky, type SkyInputs } from "../packages/sky-model/src/index.ts";

interface Case {
  name: string;
  description: string;
  inputs: SkyInputs;
}

const place = {
  cebu: { lat: 10.3157, lon: 123.8854 },
  krakow: { lat: 50.0647, lon: 19.945 },
  paramaribo: { lat: 5.852, lon: -55.2038 },
  vancouver: { lat: 49.2827, lon: -123.1207 },
  tromso: { lat: 69.6492, lon: 18.9553 },
  amsterdam: { lat: 52.3676, lon: 4.9041 },
  dubai: { lat: 25.2048, lon: 55.2708 },
  sydney: { lat: -33.8688, lon: 151.2093 },
  reykjavik: { lat: 64.1466, lon: -21.9426 },
  lagos: { lat: 6.5244, lon: 3.3792 },
  quito: { lat: -0.1807, lon: -78.4678 },
  wellington: { lat: -41.2865, lon: 174.7762 },
  darwin: { lat: -12.4634, lon: 130.8456 },
  phoenix: { lat: 33.4484, lon: -112.074 },
};

const clear = { cloud_cover: 0, precip_mm: 0, snowfall_cm: 0, wmo_code: 0 };

export const CASES: Case[] = [
  {
    name: "cebu_night_rain",
    description: "Cebu, 23:40 local on the spec date: deep night, heavy cloud and rain.",
    inputs: { ...place.cebu, time_utc: "2026-11-29T15:40:00Z", cloud_cover: 90, precip_mm: 3.2, snowfall_cm: 0, wmo_code: 63 },
  },
  {
    name: "krakow_dusk_snow",
    description: "Krakow, 16:40 local on the spec date: sun between -18 and -6 degrees, snowing under heavy cloud.",
    inputs: { ...place.krakow, time_utc: "2026-11-29T15:40:00Z", cloud_cover: 95, precip_mm: 0.8, snowfall_cm: 1.2, wmo_code: 73 },
  },
  {
    name: "paramaribo_noon_clear",
    description: "Paramaribo near local noon, clear sky, sun almost overhead.",
    inputs: { ...place.paramaribo, time_utc: "2026-09-23T15:20:00Z", ...clear },
  },
  {
    name: "vancouver_sunrise_fog",
    description: "Vancouver 6 minutes after sunrise (15:43:57Z) with fog (WMO 45).",
    inputs: { ...place.vancouver, time_utc: "2026-11-29T15:50:00Z", cloud_cover: 100, precip_mm: 0, snowfall_cm: 0, wmo_code: 45 },
  },
  {
    name: "tromso_polar_night",
    description: "Tromso at noon on the December solstice: the sun stays below the horizon all day.",
    inputs: { ...place.tromso, time_utc: "2026-12-21T11:00:00Z", cloud_cover: 60, precip_mm: 0, snowfall_cm: 0, wmo_code: 2 },
  },
  {
    name: "tromso_midnight_sun",
    description: "Tromso at local midnight (22:00Z, UTC+2) near the June solstice: the sun is still up.",
    inputs: { ...place.tromso, time_utc: "2026-06-21T22:00:00Z", cloud_cover: 10, precip_mm: 0, snowfall_cm: 0, wmo_code: 1 },
  },
  {
    name: "amsterdam_overcast_day",
    description: "Amsterdam mid-day, fully overcast and dry.",
    inputs: { ...place.amsterdam, time_utc: "2026-10-15T11:30:00Z", cloud_cover: 100, precip_mm: 0, snowfall_cm: 0, wmo_code: 3 },
  },
  {
    name: "dubai_golden_hour",
    description: "Dubai about 30 minutes before sunset: sun altitude between 0 and 10 degrees, clear.",
    inputs: { ...place.dubai, time_utc: "2026-11-29T13:00:00Z", ...clear },
  },
  {
    name: "sydney_clear_night_full_moon",
    description: "Sydney at 22:00 local on the night of the 2026-05-31 full moon: clear, moon high.",
    inputs: { ...place.sydney, time_utc: "2026-05-31T12:00:00Z", ...clear },
  },
  {
    name: "reykjavik_civil_twilight",
    description: "Reykjavik about 22 minutes after sunset: sun altitude between -6 and 0 degrees.",
    inputs: { ...place.reykjavik, time_utc: "2026-10-15T18:30:00Z", cloud_cover: 25, precip_mm: 0, snowfall_cm: 0, wmo_code: 1 },
  },
  {
    name: "lagos_heavy_rain_day",
    description: "Lagos mid-day with a full overcast and heavy rain.",
    inputs: { ...place.lagos, time_utc: "2026-07-10T11:00:00Z", cloud_cover: 100, precip_mm: 12, snowfall_cm: 0, wmo_code: 65 },
  },
  {
    name: "quito_equator_noon",
    description: "Quito at local noon at the March equinox: sun near the zenith, southern-hemisphere sun_x branch.",
    inputs: { ...place.quito, time_utc: "2026-03-20T17:10:00Z", cloud_cover: 10, precip_mm: 0, snowfall_cm: 0, wmo_code: 1 },
  },
  // Wind and storm (spec 0.2.5, decision 9).
  {
    name: "amsterdam_windy_day",
    description: "Amsterdam mid-day, partly cloudy and dry with 65 km/h gusts: wind, sun still out.",
    inputs: { ...place.amsterdam, time_utc: "2026-10-15T11:30:00Z", cloud_cover: 40, precip_mm: 0, snowfall_cm: 0, wmo_code: 2, wind_gust_kmh: 65 },
  },
  {
    name: "wellington_storm_night",
    description: "Wellington at 22:00 local in winter, moon high, broken cloud and rain with 110 km/h gusts: the storm turns light cloud heavy and hides the moon.",
    inputs: { ...place.wellington, time_utc: "2026-07-26T10:00:00Z", cloud_cover: 60, precip_mm: 3, snowfall_cm: 0, wmo_code: 63, wind_gust_kmh: 110 },
  },
  {
    name: "darwin_thunderstorm_gusts",
    description: "Darwin afternoon thunderstorm (WMO 95) with 100 km/h gusts: the thunderstorm wins, so wind, not storm.",
    inputs: { ...place.darwin, time_utc: "2026-01-20T07:00:00Z", cloud_cover: 95, precip_mm: 8, snowfall_cm: 0, wmo_code: 95, wind_gust_kmh: 100 },
  },
  // Heat (spec 0.2.6, decision 10).
  {
    name: "phoenix_heat_afternoon",
    description: "Phoenix mid-afternoon in July, clear and 43 °C: the heat sky.",
    inputs: { ...place.phoenix, time_utc: "2026-07-15T22:00:00Z", ...clear, temp_c: 43 },
  },
];

export const TOLERANCE = { angle_deg: 0.05, colour_channel: 1, minutes: 2 };

export function buildFixture(c: Case) {
  return {
    v: 1,
    name: c.name,
    description: c.description,
    inputs: c.inputs,
    expected: computeSky(c.inputs),
    tolerance: TOLERANCE,
  };
}

/** Serialised files keyed by file name. */
export function buildAll(): Map<string, string> {
  const out = new Map<string, string>();
  for (const c of CASES) out.set(`${c.name}.json`, JSON.stringify(buildFixture(c), null, 2) + "\n");
  return out;
}

const here = dirname(fileURLToPath(import.meta.url));
const isMain = process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
  const outDir = join(here, "..", "fixtures", "sky");
  const files = buildAll();
  if (process.argv.includes("--check")) {
    const stale = [...files].filter(([f, body]) => !existsSync(join(outDir, f)) || readFileSync(join(outDir, f), "utf8") !== body);
    if (stale.length) {
      console.error(`FAIL sky fixtures out of date: ${stale.map(([f]) => f).join(", ")}\nRun: npx tsx tools/gen-sky-fixtures.ts`);
      process.exit(1);
    }
    console.log(`OK: ${files.size} sky fixtures are up to date`);
  } else {
    mkdirSync(outDir, { recursive: true });
    for (const [f, body] of files) writeFileSync(join(outDir, f), body);
    console.log(`wrote ${files.size} sky fixtures to ${outDir}`);
  }
}
