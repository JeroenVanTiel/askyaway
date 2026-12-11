// Place-file handling shared by the sky card page and the desktop place view. Pure functions where
// possible so they can be unit-tested; the pages only wire them to the DOM.
import { computeSky, type SkyExpected } from "@askyaway/sky-model";
import { placeFileUrl } from "./config.ts";
import { format } from "./i18n.ts";
import type { Land } from "./sky-svg.ts";

/** The parts of place-file.v1 the web reads. */
export interface PlaceFile {
  v: 1;
  city: { id: string; name: string; country: string; admin1?: string; lat: number; lon: number; tz: string; land?: Land };
  generated_at: string;
  now: {
    temp_c: number;
    wmo_code: number;
    cloud_cover: number;
    precip_mm?: number;
    snowfall_cm?: number;
    wind_gust_kmh?: number;
    is_day: boolean;
    summary_key: string;
  };
}

export type LoadResult = { status: "ok"; place: PlaceFile } | { status: "not_found" } | { status: "error" };

/** GeoNames id from `/s/<id>/`, or null when the path is not exactly a numeric id. */
export function parseCityId(pathname: string): string | null {
  return /^\/s\/(\d+)\/?$/.exec(pathname)?.[1] ?? null;
}

/** Fetches the place file; never throws. 400 and 404 mean the id is not a known city. */
export async function loadPlace(fetchFn: (url: string) => Promise<Response>, id: string): Promise<LoadResult> {
  try {
    const res = await fetchFn(placeFileUrl(id));
    if (res.status === 404 || res.status === 400) return { status: "not_found" };
    if (!res.ok) return { status: "error" };
    const body = (await res.json()) as Partial<PlaceFile>;
    if (body?.v !== 1 || !body.city || !body.now) return { status: "error" };
    return { status: "ok", place: body as PlaceFile };
  } catch {
    return { status: "error" };
  }
}

/** 24-hour time of day in the city's own time zone. */
export function formatLocalTime(date: Date, tz: string, locale: string): string {
  return new Intl.DateTimeFormat(locale, { hour: "2-digit", minute: "2-digit", hourCycle: "h23", timeZone: tz }).format(date);
}

export function formatTemperature(celsius: number, locale: string): string {
  return new Intl.NumberFormat(locale, { style: "unit", unit: "celsius", maximumFractionDigits: 0 }).format(celsius);
}

/** The sky over the place at `date`: the shared model, fed with the place file's current conditions. */
export function skyForPlace(place: PlaceFile, date: Date): SkyExpected {
  return computeSky({
    lat: place.city.lat,
    lon: place.city.lon,
    time_utc: date.toISOString(),
    cloud_cover: place.now.cloud_cover,
    precip_mm: place.now.precip_mm ?? 0,
    snowfall_cm: place.now.snowfall_cm ?? 0,
    wmo_code: place.now.wmo_code,
    wind_gust_kmh: place.now.wind_gust_kmh,
    temp_c: place.now.temp_c,
  });
}

export interface CardView {
  city: string;
  region: string;
  time: string;
  /** Weekday in the city's time zone, capitalised, for the card's bottom line. */
  weekday: string;
  temp: string;
  summary: string;
  label: string;
  sky: SkyExpected;
  /** Landscape under the sky; hills when the place file has none. */
  land: Land;
  /** Seed for the sky's layout: the same city always draws the same sky. */
  seed: number;
}

/** Everything a sky card shows, ready for the DOM. `strings` is the catalogue for `locale`. */
export function cardView(place: PlaceFile, date: Date, locale: string, strings: Record<string, string>): CardView {
  const time = formatLocalTime(date, place.city.tz, locale);
  const day = new Intl.DateTimeFormat(locale, { weekday: "long", timeZone: place.city.tz }).format(date);
  const weekday = day.charAt(0).toLocaleUpperCase(locale) + day.slice(1);
  const temp = formatTemperature(place.now.temp_c, locale);
  const summary = strings[place.now.summary_key] ?? "";
  const region = [place.city.admin1, place.city.country].filter(Boolean).join(", ");
  const label = format(strings["web.card.label"] ?? "{city}, {time}, {temp}, {summary}", { city: place.city.name, time, temp, summary });
  return {
    city: place.city.name, region, time, weekday, temp, summary, label, sky: skyForPlace(place, date),
    land: place.city.land ?? "hills", seed: Number(place.city.id) || 1,
  };
}
