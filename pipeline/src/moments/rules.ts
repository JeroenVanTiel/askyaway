import { addDays, localDate } from "../days.ts";
import { haversineKm } from "../geo.ts";
import type { DailyForecast, Moment, MomentContext, MomentType, QuakeEvent } from "./types.ts";

// Thresholds from spec 6.3.1. heat_wave, cold_snap and storm are assumptions, fixed for the MVP.
export const HEAT_WAVE_TMAX_C = 35;
export const HEAT_WAVE_DAYS = 3;
export const COLD_SNAP_TMIN_C = -10;
export const COLD_SNAP_DAYS = 2;
export const WINDOW_START_HOURS = 48;
export const STORM_GUST_KMH = 90;
export const QUAKE_NEAR = { km: 50, minMag: 4.0 } as const;
export const QUAKE_FAR = { km: 150, minMag: 5.0 } as const;
export const QUAKE_MAX_AGE_MS = 3_600_000;
export const DEDUPE_DAYS = 7;
const MS_PER_HOUR = 3_600_000;
const MS_PER_DAY = 86_400_000;
const MAX_ID_LENGTH = 64;

const isoSeconds = (ms: number): string => new Date(ms).toISOString().replace(/\.\d{3}Z$/, "Z");

/**
 * Deterministic id from city, type and date (plus an event id for earthquakes), so a retried job
 * produces the same id and never a duplicate. Capped at 64 characters (push-payload.v1).
 */
export function momentId(cityId: string, type: MomentType, date: string, suffix?: string): string {
  const id = `${cityId}-${type}-${date}${suffix ? `-${suffix}` : ""}`;
  return id.slice(0, MAX_ID_LENGTH);
}

/** First day of a run of `length` consecutive days matching `test`, where the run starts within 48 hours. */
function runStartsWithin48h(daily: DailyForecast[], nowMs: number, length: number, test: (d: DailyForecast) => boolean): DailyForecast | null {
  for (let i = 0; i + length <= daily.length; i++) {
    const first = daily[i]!;
    if (first.endMs <= nowMs) continue; // already over
    if (first.startMs > nowMs + WINDOW_START_HOURS * MS_PER_HOUR) break;
    if (daily.slice(i, i + length).every(test)) return first;
  }
  return null;
}

const normal = (ctx: MomentContext, type: MomentType, data?: Record<string, unknown>): Moment => ({
  id: momentId(ctx.city.id, type, localDate(ctx.nowMs, ctx.city.tz)),
  type,
  severity: "normal",
  at: isoSeconds(ctx.nowMs),
  ...(data ? { data } : {}),
});

/** Earthquake rule on its own (the earthquake_watch job has no forecast to evaluate). */
export function evaluateEarthquakes(city: MomentContext["city"], nowMs: number, quakes: QuakeEvent[]): Moment[] {
  const out: Moment[] = [];
  for (const q of quakes) {
    const age = nowMs - q.timeMs;
    if (age < 0 || age > QUAKE_MAX_AGE_MS) continue;
    const km = haversineKm(city.lat, city.lon, q.lat, q.lon);
    const hit = (km <= QUAKE_NEAR.km && q.mag >= QUAKE_NEAR.minMag) || (km <= QUAKE_FAR.km && q.mag >= QUAKE_FAR.minMag);
    if (!hit) continue;
    out.push({
      id: momentId(city.id, "earthquake", localDate(q.timeMs, city.tz), q.id),
      type: "earthquake",
      severity: "severe",
      at: isoSeconds(q.timeMs),
      data: { mag: q.mag, distance_km: Math.round(km) },
    });
  }
  return out;
}

/** Evaluates all 7 rules and returns candidates. Dedupe against earlier moments is separate. */
export function evaluateRules(ctx: MomentContext): Moment[] {
  const out: Moment[] = [];

  if (ctx.snowfallLast3hCm > 0 && ctx.noSnowInLast120d) {
    out.push(normal(ctx, "first_snow", { snowfall_cm: Math.round(ctx.snowfallLast3hCm * 10) / 10 }));
  }

  const hot = runStartsWithin48h(ctx.daily, ctx.nowMs, HEAT_WAVE_DAYS, (d) => d.tmax >= HEAT_WAVE_TMAX_C);
  if (hot) out.push(normal(ctx, "heat_wave", { from: hot.date, days: HEAT_WAVE_DAYS }));

  const cold = runStartsWithin48h(ctx.daily, ctx.nowMs, COLD_SNAP_DAYS, (d) => d.tmin <= COLD_SNAP_TMIN_C);
  if (cold) out.push(normal(ctx, "cold_snap", { from: cold.date, days: COLD_SNAP_DAYS }));

  if (ctx.maxGustNext24hKmh >= STORM_GUST_KMH) {
    out.push(normal(ctx, "storm", { gust_kmh: Math.round(ctx.maxGustNext24hKmh) }));
  }

  out.push(...evaluateEarthquakes(ctx.city, ctx.nowMs, ctx.quakes));

  const alerts = ctx.hazards.filter((h) => h.level !== "green");
  const alert = alerts.find((h) => h.level === "red") ?? alerts[0];
  if (alert) out.push({ ...normal(ctx, "hazard_alert", { level: alert.level }), severity: "severe" });

  const tomorrow = addDays(localDate(ctx.nowMs, ctx.city.tz), 1);
  const holiday = ctx.days.find((d) => d.kind === "public_holiday" && d.date === tomorrow);
  if (holiday) out.push(normal(ctx, "holiday_tomorrow", { name_key: holiday.name_key, date: holiday.date }));

  return out;
}

/**
 * Drops candidates already known: same id, or (except earthquakes) the same type within the last 7
 * days. Among the candidates themselves, one per non-earthquake type is kept.
 */
export function dedupeMoments(candidates: Moment[], recent: Pick<Moment, "id" | "type" | "at">[], nowMs: number): Moment[] {
  const known = [...recent];
  const kept: Moment[] = [];
  for (const c of candidates) {
    const seen = known.some((r) => {
      if (r.id === c.id) return true;
      if (c.type === "earthquake" || r.type !== c.type) return false;
      return nowMs - Date.parse(r.at) < DEDUPE_DAYS * MS_PER_DAY;
    });
    if (seen) continue;
    kept.push(c);
    known.push(c);
  }
  return kept;
}
