import { localDate } from "../days.ts";
import { localMidnightMs } from "../tz.ts";
import { round, type Outlook, type OutlookDay } from "./types.ts";

const MS_PER_HOUR = 3_600_000;
/** A local day needs this many hourly values to count (23-hour DST days still qualify). */
const MIN_HOURS_PER_DAY = 22;

export interface OutlookInput {
  /** Hourly instants in ms, ascending. */
  times: number[];
  temp: number[];
  snow: number[];
  /** Hourly wind gusts, when the upstream sent them. */
  gust?: Array<number | null>;
  nowMs: number;
  currentGustKmh: number;
  tz: string;
}

/**
 * Local-day extremes from the hourly series (a day's max/min is the hourly max/min, slightly more
 * conservative than the upstream daily value), snowfall over the last 3 hours, and the highest gust
 * in the next 24 hours. Days with missing hours are dropped.
 */
export function computeOutlook(input: OutlookInput): Outlook {
  const { times, temp, snow, gust, nowMs, tz } = input;
  const hourMs = Math.floor(nowMs / MS_PER_HOUR) * MS_PER_HOUR;

  // An hourly value covers the hour before its timestamp, so the last 3 hours are the entries
  // stamped hourMs-2h .. hourMs.
  let snowfall = 0;
  times.forEach((t, i) => {
    if (t >= hourMs - 2 * MS_PER_HOUR && t <= hourMs) snowfall += snow[i] ?? 0;
  });

  let maxGust = input.currentGustKmh;
  if (gust) {
    times.forEach((t, i) => {
      const g = gust[i];
      if (t > hourMs && t <= hourMs + 24 * MS_PER_HOUR && typeof g === "number") maxGust = Math.max(maxGust, g);
    });
  }

  const byDate = new Map<string, number[]>();
  times.forEach((t, i) => {
    const d = localDate(t, tz);
    const list = byDate.get(d);
    if (list) list.push(temp[i]!);
    else byDate.set(d, [temp[i]!]);
  });
  const daily: OutlookDay[] = [];
  for (const [date, temps] of [...byDate.entries()].sort(([a], [b]) => a.localeCompare(b))) {
    if (temps.length < MIN_HOURS_PER_DAY) continue;
    const [y, m, d] = date.split("-").map(Number) as [number, number, number];
    const next = new Date(Date.UTC(y, m - 1, d + 1)).toISOString().slice(0, 10);
    daily.push({ date, startMs: localMidnightMs(date, tz), endMs: localMidnightMs(next, tz), tmax: Math.max(...temps), tmin: Math.min(...temps) });
  }

  return { snowfallLast3hCm: round(snowfall, 2), maxGustNext24hKmh: round(maxGust, 1), daily };
}
