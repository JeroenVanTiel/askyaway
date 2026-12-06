/** Normalised forecast shared by both upstream sources; the place-file builder only sees this. */
export interface WeatherNow {
  temp_c: number;
  wmo_code: number;
  cloud_cover: number;
  precip_mm: number;
  snowfall_cm: number;
  /** Absent from MET Norway compact responses. */
  wind_gust_kmh?: number;
  is_day: boolean;
}

export interface WeatherHour {
  /** ISO 8601 UTC at a whole hour, e.g. 2026-12-06T00:00:00Z */
  t: string;
  temp_c: number;
  wmo_code: number;
  cloud_cover: number;
  precip_mm: number;
  snowfall_cm: number;
}

export interface Weather {
  source: "open-meteo" | "met-norway";
  now: WeatherNow;
  /** Exactly HOURLY_COUNT entries, starting at the current hour. */
  hourly: WeatherHour[];
}

export const HOURLY_COUNT = 48;

export interface Place {
  lat: number;
  lon: number;
}

export const round = (n: number, decimals: number): number => {
  const f = 10 ** decimals;
  return Math.round(n * f) / f;
};
