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

/** One local calendar day of the forecast; startMs and endMs are the instants of local midnight. */
export interface OutlookDay {
  date: string;
  startMs: number;
  endMs: number;
  tmax: number;
  tmin: number;
}

/**
 * What the moment rules need beyond the place file, taken from the same upstream response so a
 * refresh stays at one weather call per city (NFR-004). Absent when only MET Norway answered.
 */
export interface Outlook {
  /** Snowfall over the last 3 hours. */
  snowfallLast3hCm: number;
  /** Highest gust now or within the next 24 hours. */
  maxGustNext24hKmh: number;
  daily: OutlookDay[];
}

export interface Weather {
  source: "open-meteo" | "met-norway";
  now: WeatherNow;
  /** Exactly HOURLY_COUNT entries, starting at the current hour. */
  hourly: WeatherHour[];
  outlook?: Outlook;
}

export const HOURLY_COUNT = 48;

export interface Place {
  lat: number;
  lon: number;
  /** IANA zone; needed for the local-day outlook. */
  tz?: string;
}

export const round = (n: number, decimals: number): number => {
  const f = 10 ** decimals;
  return Math.round(n * f) / f;
};
