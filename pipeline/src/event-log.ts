import type { R2Bucket } from "@cloudflare/workers-types";
import { addDays } from "./days.ts";
import type { Moment } from "./moments/index.ts";

// Per-city event log in R2 (`events/<city_id>.json`): days with snowfall and moments sent. It
// feeds the first_snow rule (120 days of "no snow") and the 7-day dedupe. Dates are UTC dates.
export const EVENT_LOG_RETENTION_DAYS = 130;
export const HISTORY_FALLBACK_DAYS = 120;
const MS_PER_DAY = 86_400_000;
const ARCHIVE_TIMEOUT_MS = 5000;

export interface EventLog {
  v: 1;
  /** When logging started for this city; survives trimming, so it measures the log's real age. */
  first_logged_at: string;
  snow: Array<{ d: string; cm: number }>;
  moments: Moment[];
}

export const eventLogKey = (cityId: string): string => `events/${cityId}.json`;

const isoSeconds = (ms: number): string => new Date(ms).toISOString().replace(/\.\d{3}Z$/, "Z");
const utcDate = (ms: number): string => new Date(ms).toISOString().slice(0, 10);

export async function loadEventLog(bucket: Pick<R2Bucket, "get">, cityId: string, nowMs: number): Promise<EventLog> {
  try {
    const obj = await bucket.get(eventLogKey(cityId));
    if (obj) {
      const log = JSON.parse(await obj.text()) as Partial<EventLog>;
      if (log.v === 1 && typeof log.first_logged_at === "string") {
        return { v: 1, first_logged_at: log.first_logged_at, snow: log.snow ?? [], moments: log.moments ?? [] };
      }
    }
  } catch {
    // A corrupt log is replaced by a fresh one; the archive fallback covers the gap.
  }
  return { v: 1, first_logged_at: isoSeconds(nowMs), snow: [], moments: [] };
}

/** Drops entries older than 130 days (in place). */
export function trimEventLog(log: EventLog, nowMs: number): EventLog {
  const cutoff = utcDate(nowMs - EVENT_LOG_RETENTION_DAYS * MS_PER_DAY);
  log.snow = log.snow.filter((s) => s.d >= cutoff);
  log.moments = log.moments.filter((m) => m.at.slice(0, 10) >= cutoff);
  return log;
}

export async function saveEventLog(bucket: Pick<R2Bucket, "put">, cityId: string, log: EventLog, nowMs: number): Promise<void> {
  await bucket.put(eventLogKey(cityId), JSON.stringify(trimEventLog(log, nowMs)), { httpMetadata: { contentType: "application/json" } });
}

/** Records snowfall for the UTC day of `nowMs`, keeping the largest value seen that day. */
export function recordSnow(log: EventLog, nowMs: number, cm: number): void {
  if (!(cm > 0)) return;
  const d = utcDate(nowMs);
  const entry = log.snow.find((s) => s.d === d);
  if (entry) entry.cm = Math.max(entry.cm, cm);
  else log.snow.push({ d, cm });
}

export function recordMoments(log: EventLog, moments: Moment[]): void {
  for (const m of moments) if (!log.moments.some((x) => x.id === m.id)) log.moments.push(m);
}

export interface HistoryDeps {
  fetcher: typeof fetch;
}

export function archiveUrl(place: { lat: number; lon: number }, startDate: string, endDate: string): string {
  const q = new URLSearchParams({
    latitude: String(place.lat),
    longitude: String(place.lon),
    start_date: startDate,
    end_date: endDate,
    daily: "snowfall_sum",
    timezone: "GMT",
  });
  return `https://archive-api.open-meteo.com/v1/archive?${q.toString()}`;
}

/**
 * True when no snowfall is recorded in the 120 days before today. Until the log is 120 days old it
 * cannot answer alone, so the Open-Meteo historical API fills in (log entries still count, because
 * the archive lags a few days). An unreachable archive answers false: no first_snow is claimed
 * without evidence, and the next refresh tries again.
 */
export async function noSnowInPrevious120Days(
  deps: HistoryDeps,
  place: { lat: number; lon: number },
  log: EventLog,
  nowMs: number,
): Promise<boolean> {
  const today = utcDate(nowMs);
  const windowStart = addDays(today, -HISTORY_FALLBACK_DAYS);
  if (log.snow.some((s) => s.d >= windowStart && s.d < today && s.cm > 0)) return false;

  const logAgeMs = nowMs - Date.parse(log.first_logged_at);
  if (logAgeMs >= HISTORY_FALLBACK_DAYS * MS_PER_DAY) return true;

  try {
    const res = await deps.fetcher(archiveUrl(place, windowStart, addDays(today, -1)), { signal: AbortSignal.timeout(ARCHIVE_TIMEOUT_MS) });
    if (!res.ok) return false;
    const body = (await res.json()) as { daily?: { snowfall_sum?: Array<number | null> } };
    const sums = body.daily?.snowfall_sum;
    if (!Array.isArray(sums)) return false;
    return !sums.some((v) => typeof v === "number" && v > 0);
  } catch {
    return false;
  }
}
