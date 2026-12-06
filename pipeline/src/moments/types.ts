import type { PlaceDay } from "../days.ts";

export const MOMENT_TYPES = ["first_snow", "heat_wave", "cold_snap", "storm", "earthquake", "hazard_alert", "holiday_tomorrow"] as const;
export type MomentType = (typeof MOMENT_TYPES)[number];

/** A place-file `moments` item (and the shape kept in the event log). */
export interface Moment {
  id: string;
  type: MomentType;
  severity: "normal" | "severe";
  at: string;
  data?: Record<string, unknown>;
}

/** One local calendar day of the forecast. startMs/endMs are the instants of local midnight. */
export interface DailyForecast {
  date: string;
  startMs: number;
  endMs: number;
  tmax: number;
  tmin: number;
}

/** USGS event reduced to what the rules need. */
export interface QuakeEvent {
  id: string;
  mag: number;
  lat: number;
  lon: number;
  timeMs: number;
}

/** A GDACS alert whose area already contains the city (see hazards/gdacs.ts). */
export interface HazardAlert {
  id: string;
  level: "green" | "orange" | "red";
}

/** Everything the rules read; gathered by the caller so the rules stay pure. */
export interface MomentContext {
  city: { id: string; lat: number; lon: number; tz: string };
  nowMs: number;
  /** Snowfall summed over the last 3 hours. */
  snowfallLast3hCm: number;
  /** True when no snowfall is recorded in the previous 120 days (event log or archive). */
  noSnowInLast120d: boolean;
  daily: DailyForecast[];
  /** Highest forecast gust in the next 24 hours. */
  maxGustNext24hKmh: number;
  days: PlaceDay[];
  quakes: QuakeEvent[];
  hazards: HazardAlert[];
}
