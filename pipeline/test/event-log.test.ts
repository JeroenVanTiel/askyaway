import { afterAll, beforeAll, describe, expect, it } from "vitest";
import {
  EVENT_LOG_RETENTION_DAYS,
  HISTORY_FALLBACK_DAYS,
  eventLogKey,
  loadEventLog,
  noSnowInPrevious120Days,
  recordMoments,
  recordSnow,
  saveEventLog,
  trimEventLog,
  type EventLog,
} from "../src/event-log.ts";
import type { Moment } from "../src/moments/index.ts";
import { createBindings, type TestBindings } from "./helpers/bindings.ts";
import { MUNICH, fakeFetch } from "./helpers/recordings.ts";

const MS_DAY = 86_400_000;
const NOW = Date.parse("2026-12-06T12:00:00Z");
const daysAgo = (n: number) => new Date(NOW - n * MS_DAY).toISOString();
const dateAgo = (n: number) => daysAgo(n).slice(0, 10);

let b: TestBindings;
beforeAll(async () => {
  b = await createBindings();
});
afterAll(async () => {
  await b.dispose();
});

const logOf = (firstLoggedDaysAgo: number, snowDaysAgo: number[] = []): EventLog => ({
  v: 1,
  first_logged_at: daysAgo(firstLoggedDaysAgo),
  snow: snowDaysAgo.map((n) => ({ d: dateAgo(n), cm: 1 })),
  moments: [],
});

/** Archive stand-in: daily snowfall_sum for the requested range, with chosen days snowy. */
function archive(snowyDaysAgo: number[] = [], fail = false) {
  return fakeFetch((url) => {
    if (fail || url.hostname !== "archive-api.open-meteo.com") return new Response("nope", { status: 500 });
    const start = Date.parse(url.searchParams.get("start_date")! + "T00:00:00Z");
    const end = Date.parse(url.searchParams.get("end_date")! + "T00:00:00Z");
    const time: string[] = [];
    const snowfall_sum: Array<number | null> = [];
    for (let t = start; t <= end; t += MS_DAY) {
      time.push(new Date(t).toISOString().slice(0, 10));
      const ago = Math.floor((NOW - t) / MS_DAY);
      snowfall_sum.push(snowyDaysAgo.includes(ago) ? 2.5 : 0);
    }
    return Response.json({ daily: { time, snowfall_sum } });
  });
}

describe("event log storage", () => {
  it("lives in R2 under events/<city_id>.json, outside the places/ prefix", async () => {
    expect(eventLogKey("2867714")).toBe("events/2867714.json");
    const log = await loadEventLog(b.env.PLACES, "2867714", NOW);
    expect(log).toEqual({ v: 1, first_logged_at: new Date(NOW).toISOString().replace(/\.\d{3}Z$/, "Z"), snow: [], moments: [] });
    recordSnow(log, NOW, 0.8);
    await saveEventLog(b.env.PLACES, "2867714", log, NOW);
    const again = await loadEventLog(b.env.PLACES, "2867714", NOW + 1000);
    expect(again.snow).toEqual([{ d: "2026-12-06", cm: 0.8 }]);
    expect(again.first_logged_at).toBe(log.first_logged_at);
  });

  it("keeps the largest snowfall per day instead of adding entries", () => {
    const log = logOf(10);
    recordSnow(log, NOW, 0.5);
    recordSnow(log, NOW + 3 * 3600_000, 1.5);
    recordSnow(log, NOW, 0.2);
    expect(log.snow).toEqual([{ d: "2026-12-06", cm: 1.5 }]);
  });

  it("ignores zero snowfall", () => {
    const log = logOf(10);
    recordSnow(log, NOW, 0);
    expect(log.snow).toEqual([]);
  });

  it("records moments once per id", () => {
    const log = logOf(10);
    const m: Moment = { id: "1-storm-2026-12-06", type: "storm", severity: "normal", at: daysAgo(0) };
    recordMoments(log, [m]);
    recordMoments(log, [m]);
    expect(log.moments).toEqual([m]);
  });

  it("is trimmed to 130 days on save", () => {
    expect(EVENT_LOG_RETENTION_DAYS).toBe(130);
    const old: Moment = { id: "old", type: "storm", severity: "normal", at: daysAgo(131) };
    const recent: Moment = { id: "recent", type: "storm", severity: "normal", at: daysAgo(129) };
    const log: EventLog = { ...logOf(200, [131, 129, 1]), moments: [old, recent] };
    trimEventLog(log, NOW);
    expect(log.snow.map((s) => s.d)).toEqual([dateAgo(129), dateAgo(1)]);
    expect(log.moments.map((m) => m.id)).toEqual(["recent"]);
    expect(log.first_logged_at).toBe(daysAgo(200)); // the log's age survives trimming
  });
});

describe("first_snow history check", () => {
  it("uses the Open-Meteo archive while the log is younger than 120 days", async () => {
    expect(HISTORY_FALLBACK_DAYS).toBe(120);
    const f = archive([]);
    const ok = await noSnowInPrevious120Days({ fetcher: f.fetcher }, MUNICH, logOf(30), NOW);
    expect(ok).toBe(true);
    expect(f.calls).toHaveLength(1);
    const q = f.calls[0]!.url;
    expect(q.hostname).toBe("archive-api.open-meteo.com");
    expect(q.searchParams.get("daily")).toBe("snowfall_sum");
    expect(q.searchParams.get("start_date")).toBe(dateAgo(120));
    expect(q.searchParams.get("end_date")).toBe(dateAgo(1));
    expect(q.searchParams.get("latitude")).toBe(String(MUNICH.lat));
  });

  it("is false when the archive shows snow inside the window", async () => {
    expect(await noSnowInPrevious120Days({ fetcher: archive([75]).fetcher }, MUNICH, logOf(30), NOW)).toBe(false);
    expect(await noSnowInPrevious120Days({ fetcher: archive([120]).fetcher }, MUNICH, logOf(30), NOW)).toBe(false);
    expect(await noSnowInPrevious120Days({ fetcher: archive([1]).fetcher }, MUNICH, logOf(30), NOW)).toBe(false);
  });

  it("also counts snow in the young log (the archive lags a few days)", async () => {
    expect(await noSnowInPrevious120Days({ fetcher: archive([]).fetcher }, MUNICH, logOf(30, [2]), NOW)).toBe(false);
  });

  it("ignores snow logged today: that is the event being evaluated", async () => {
    const log = logOf(30);
    recordSnow(log, NOW, 1);
    expect(await noSnowInPrevious120Days({ fetcher: archive([]).fetcher }, MUNICH, log, NOW)).toBe(true);
  });

  it("does not claim a first snow when the archive is unreachable", async () => {
    expect(await noSnowInPrevious120Days({ fetcher: archive([], true).fetcher }, MUNICH, logOf(30), NOW)).toBe(false);
  });

  it("trusts the log alone, with no archive call, once it is 120 days old", async () => {
    const f = archive([75]);
    expect(await noSnowInPrevious120Days({ fetcher: f.fetcher }, MUNICH, logOf(120), NOW)).toBe(true);
    expect(f.calls).toHaveLength(0);
    expect(await noSnowInPrevious120Days({ fetcher: f.fetcher }, MUNICH, logOf(125, [60]), NOW)).toBe(false);
    expect(await noSnowInPrevious120Days({ fetcher: f.fetcher }, MUNICH, logOf(125, [121]), NOW)).toBe(true);
    expect(f.calls).toHaveLength(0);
  });

  it("still uses the archive at 119 days of log age", async () => {
    const f = archive([]);
    await noSnowInPrevious120Days({ fetcher: f.fetcher }, MUNICH, logOf(119), NOW);
    expect(f.calls).toHaveLength(1);
  });
});
