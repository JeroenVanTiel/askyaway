import type { KVNamespace, R2Bucket } from "@cloudflare/workers-types";
import { sunEvents } from "@askyaway/sky-model";
import type { ImportantDaysTable } from "@askyaway/important-days";
import { validate } from "./generated/validate-place-file.js";
import { addDays, buildDays, localDate, type PlaceDay } from "./days.ts";
import type { Moment } from "./moments/types.ts";
import { summaryKey } from "./summary-key.ts";
import { fetchWeather, type Weather, type WeatherHour, type WeatherNow } from "./weather/index.ts";

export const MAX_PLACE_FILE_BYTES = 24000;
const MS_PER_DAY = 86_400_000;

export interface CityMeta {
  id: string;
  name: string;
  country: string;
  admin1?: string;
  lat: number;
  lon: number;
  tz: string;
  /** Landscape under the sky (city-index.v1 column 9); missing means hills. */
  land?: "hills" | "mountains" | "coast" | "dunes" | "city";
}

export type { Moment };

interface SunDay {
  date: string;
  sunrise: string | null;
  sunset: string | null;
  polar: "day" | "night" | null;
}

/** place-file.v1 (schemas/place-file.v1.schema.json). */
export interface PlaceFile {
  v: 1;
  city: CityMeta;
  generated_at: string;
  source: Weather["source"];
  now: WeatherNow & { summary_key: string };
  hourly: WeatherHour[];
  sun: SunDay[];
  days: PlaceDay[];
  moments: Moment[];
  attribution: string[];
}

export interface BuildDeps {
  fetcher: typeof fetch;
  /** Holiday cache (see days.ts). */
  kv: Pick<KVNamespace, "get" | "put">;
  places: Pick<R2Bucket, "get" | "head" | "put">;
  openMeteoKey?: string;
  metUserAgent?: string;
  table?: ImportantDaysTable;
  /**
   * Moments job hook: called with the fetched weather and days, returns the moments to publish.
   * It lets one weather call serve both the place file and the moment rules (NFR-004).
   */
  momentsFor?: (input: { weather: Weather; days: PlaceDay[] }) => Moment[] | Promise<Moment[]>;
}

export class BuildError extends Error {
  constructor(
    public readonly code: "weather_unavailable" | "invalid" | "too_large",
    message: string,
  ) {
    super(message);
  }
}

export const placeKey = (cityId: string): string => `places/${cityId}.json`;

const isoSeconds = (ms: number): string => new Date(ms).toISOString().replace(/\.\d{3}Z$/, "Z");

/** Sunrise and sunset for the next 3 local days, from the shared sky-model package. */
function sunDays(city: CityMeta, nowMs: number): SunDay[] {
  const today = localDate(nowMs, city.tz);
  return [0, 1, 2].map((offset) => {
    const date = addDays(today, offset);
    const [y, m, d] = date.split("-").map(Number) as [number, number, number];
    // sunEvents works on the local mean solar day; pick its noon.
    const noon = (Date.UTC(y, m - 1, d) / MS_PER_DAY + 0.5 - city.lon / 360) * MS_PER_DAY;
    const ev = sunEvents(city.lat, city.lon, noon);
    return {
      date,
      sunrise: ev.sunrise === null ? null : isoSeconds(ev.sunrise),
      sunset: ev.sunset === null ? null : isoSeconds(ev.sunset),
      polar: ev.polar,
    };
  });
}

const SOURCE_ATTRIBUTION: Record<Weather["source"], string> = {
  "open-meteo": "Weather data by Open-Meteo.com (CC BY 4.0)",
  "met-norway": "Weather data by MET Norway (CC BY 4.0)",
};

/**
 * Assembles and validates a place file; writes nothing. Moments belong to the moments job (S06)
 * and are passed in.
 */
export async function buildPlaceFile(
  deps: BuildDeps,
  city: CityMeta,
  nowMs: number,
  moments: Moment[] = [],
): Promise<{ file: PlaceFile; body: string }> {
  let weather: Weather;
  try {
    weather = await fetchWeather(deps.fetcher, city, { openMeteoKey: deps.openMeteoKey, metUserAgent: deps.metUserAgent });
  } catch (e) {
    throw new BuildError("weather_unavailable", e instanceof Error ? e.message : String(e));
  }
  const days = await buildDays({ fetcher: deps.fetcher, kv: deps.kv, table: deps.table }, city, nowMs);

  const published = deps.momentsFor ? await deps.momentsFor({ weather, days }) : moments;

  const file: PlaceFile = {
    v: 1,
    city: { id: city.id, name: city.name, country: city.country, ...(city.admin1 ? { admin1: city.admin1 } : {}), lat: city.lat, lon: city.lon, tz: city.tz, ...(city.land ? { land: city.land } : {}) },
    generated_at: isoSeconds(nowMs),
    source: weather.source,
    now: { ...weather.now, summary_key: summaryKey(weather.now.wmo_code, weather.now.is_day, weather.now.wind_gust_kmh) },
    hourly: weather.hourly,
    sun: sunDays(city, nowMs),
    days,
    moments: published,
    attribution: [SOURCE_ATTRIBUTION[weather.source], "GeoNames (CC BY 4.0)", "Public holidays by Nager.Date (MIT)"],
  };

  if (!validate(file)) {
    const first = validate.errors?.[0];
    throw new BuildError("invalid", `place file fails place-file.v1: ${first?.instancePath ?? ""} ${first?.message ?? ""}`.trim());
  }
  const body = JSON.stringify(file);
  const bytes = new TextEncoder().encode(body).length;
  if (bytes >= MAX_PLACE_FILE_BYTES) throw new BuildError("too_large", `place file is ${bytes} bytes (limit ${MAX_PLACE_FILE_BYTES})`);
  return { file, body };
}

export async function existingMoments(places: BuildDeps["places"], cityId: string): Promise<Moment[]> {
  try {
    const obj = await places.get(placeKey(cityId));
    const parsed = obj ? (JSON.parse(await obj.text()) as { moments?: Moment[] }) : null;
    return Array.isArray(parsed?.moments) ? parsed.moments : [];
  } catch {
    return [];
  }
}

/**
 * Builds and stores places/<id>.json. The write happens only after validation passes, so a failed
 * build leaves the previous object in place. When `moments` is omitted the previous file's moments
 * are carried over, so an hourly rebuild never erases them.
 */
export async function buildAndStore(deps: BuildDeps, city: CityMeta, nowMs: number, moments?: Moment[]): Promise<PlaceFile> {
  const { file, body } = await buildPlaceFile(deps, city, nowMs, moments ?? (deps.momentsFor ? [] : await existingMoments(deps.places, city.id)));
  await deps.places.put(placeKey(city.id), body, {
    httpMetadata: { contentType: "application/json" },
    customMetadata: { generated_at: file.generated_at },
  });
  return file;
}
