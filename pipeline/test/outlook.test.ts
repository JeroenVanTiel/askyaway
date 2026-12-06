import { describe, expect, it } from "vitest";
import { localMidnightMs } from "../src/tz.ts";
import { computeOutlook } from "../src/weather/outlook.ts";
import { openMeteoUrl, parseOpenMeteo } from "../src/weather/open-meteo.ts";
import { MUNICH, recording } from "./helpers/recordings.ts";

const H = 3_600_000;
const iso = (ms: number) => new Date(ms).toISOString().slice(0, 16);

/** Open-Meteo-shaped response: hourly from yesterday 00:00 GMT for `days` days; `now` is 2026-07-10T12:20Z. */
function response(opts: { days?: number; temp?: (ms: number) => number; snow?: (ms: number) => number; gust?: (ms: number) => number; withGust?: boolean } = {}) {
  const start = Date.parse("2026-07-09T00:00:00Z");
  const n = (opts.days ?? 7) * 24;
  const time: string[] = [];
  const cols: Record<string, number[]> = { temperature_2m: [], weather_code: [], cloud_cover: [], precipitation: [], snowfall: [], wind_gusts_10m: [] };
  for (let i = 0; i < n; i++) {
    const t = start + i * H;
    time.push(iso(t));
    cols.temperature_2m!.push(opts.temp?.(t) ?? 20);
    cols.weather_code!.push(0);
    cols.cloud_cover!.push(10);
    cols.precipitation!.push(0);
    cols.snowfall!.push(opts.snow?.(t) ?? 0);
    cols.wind_gusts_10m!.push(opts.gust?.(t) ?? 15);
  }
  if (opts.withGust === false) delete (cols as Record<string, unknown>).wind_gusts_10m;
  return {
    current: { time: "2026-07-10T12:20", temperature_2m: 20, weather_code: 0, cloud_cover: 10, precipitation: 0, snowfall: 0, wind_gusts_10m: 18, is_day: 1 },
    hourly: { time, ...cols },
  };
}

describe("local midnight", () => {
  it("resolves the instant of local midnight, DST included", () => {
    expect(new Date(localMidnightMs("2026-07-10", "UTC")).toISOString()).toBe("2026-07-10T00:00:00.000Z");
    expect(new Date(localMidnightMs("2026-07-10", "Europe/Berlin")).toISOString()).toBe("2026-07-09T22:00:00.000Z");
    expect(new Date(localMidnightMs("2026-12-06", "Europe/Berlin")).toISOString()).toBe("2026-12-05T23:00:00.000Z");
    expect(new Date(localMidnightMs("2026-07-10", "Pacific/Auckland")).toISOString()).toBe("2026-07-09T12:00:00.000Z");
    expect(new Date(localMidnightMs("2026-07-10", "America/New_York")).toISOString()).toBe("2026-07-10T04:00:00.000Z");
  });
});

describe("Open-Meteo request", () => {
  it("is still a single call that also carries gusts and 6 forecast days plus yesterday", () => {
    const q = new URL(openMeteoUrl(MUNICH)).searchParams;
    expect(q.get("hourly")).toContain("wind_gusts_10m");
    expect(q.get("forecast_days")).toBe("6");
    expect(q.get("past_days")).toBe("1");
  });
});

describe("outlook", () => {
  it("is omitted when no time zone is known, and for the recorded response without gusts it still parses", () => {
    expect(parseOpenMeteo(response()).outlook).toBeUndefined();
    const w = parseOpenMeteo(recording("open-meteo-muenchen.json"), MUNICH);
    expect(w.outlook?.daily.length).toBeGreaterThan(0);
    expect(w.outlook?.maxGustNext24hKmh).toBe(w.now.wind_gust_kmh);
  });

  it("builds local days with max and min from the hourly series", () => {
    const w = parseOpenMeteo(response({ temp: (t) => 10 + (new Date(t).getUTCHours() === 15 ? 25 : 0) }), { ...MUNICH, tz: "UTC" });
    const o = w.outlook!;
    expect(o.daily.map((d) => d.date)).toEqual(["2026-07-09", "2026-07-10", "2026-07-11", "2026-07-12", "2026-07-13", "2026-07-14", "2026-07-15"]);
    expect(o.daily[1]).toMatchObject({ tmax: 35, tmin: 10, startMs: Date.parse("2026-07-10T00:00:00Z"), endMs: Date.parse("2026-07-11T00:00:00Z") });
  });

  it("uses local days, not GMT days (Auckland, UTC+12)", () => {
    // Warm only between 13:00 and 23:00 GMT on the 10th, which is the 11th local.
    const w = parseOpenMeteo(response({ temp: (t) => (t >= Date.parse("2026-07-10T13:00:00Z") && t < Date.parse("2026-07-11T00:00:00Z") ? 36 : 5) }), { ...MUNICH, tz: "Pacific/Auckland" });
    const day = w.outlook!.daily.find((d) => d.date === "2026-07-11")!;
    expect(day.tmax).toBe(36);
    expect(day.startMs).toBe(Date.parse("2026-07-10T12:00:00Z"));
    expect(w.outlook!.daily.find((d) => d.date === "2026-07-10")!.tmax).toBe(5);
  });

  it("drops the incomplete day at the end of the series", () => {
    const o = parseOpenMeteo(response({ days: 6 }), { ...MUNICH, tz: "America/New_York" }).outlook!;
    // 6 days of GMT hours from 07-09 00:00Z end 07-14 19:00 New York time: that day is partial.
    expect(o.daily.at(-1)!.date).toBe("2026-07-13");
  });

  it("sums snowfall over the last 3 hourly entries (11:00, 12:00 and the 10:00 hour)", () => {
    const at = (h: number) => Date.parse(`2026-07-10T${String(h).padStart(2, "0")}:00:00Z`);
    const snow = (t: number) => (t === at(10) ? 0.2 : t === at(11) ? 0.3 : t === at(12) ? 0.4 : t === at(9) ? 5 : t === at(13) ? 7 : 0);
    const o = parseOpenMeteo(response({ snow }), { ...MUNICH, tz: "UTC" }).outlook!;
    expect(o.snowfallLast3hCm).toBeCloseTo(0.9, 5);
  });

  it("takes the highest gust in the next 24 hours, ignoring earlier and later hours", () => {
    const at = (iso: string) => Date.parse(iso);
    const gust = (t: number) => (t === at("2026-07-11T11:00:00Z") ? 101 : t === at("2026-07-11T13:00:00Z") ? 140 : t === at("2026-07-10T08:00:00Z") ? 150 : 20);
    const o = parseOpenMeteo(response({ gust }), { ...MUNICH, tz: "UTC" }).outlook!;
    expect(o.maxGustNext24hKmh).toBe(101);
  });

  it("falls back to the current gust when the hourly column is absent", () => {
    const o = parseOpenMeteo(response({ withGust: false }), { ...MUNICH, tz: "UTC" }).outlook!;
    expect(o.maxGustNext24hKmh).toBe(18);
  });

  it("computeOutlook is pure over its input", () => {
    const o = computeOutlook({ times: [], temp: [], snow: [], nowMs: 0, currentGustKmh: 3, tz: "UTC" });
    expect(o).toEqual({ snowfallLast3hCm: 0, maxGustNext24hKmh: 3, daily: [] });
  });
});
