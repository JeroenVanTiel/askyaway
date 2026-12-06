import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";
import { placeKey } from "../src/build.ts";
import { loadEventLog } from "../src/event-log.ts";
import { clearTokenCache } from "../src/fcm.ts";
import type { GdacsArea } from "../src/hazards/gdacs.ts";
import { cityJobDeps } from "../src/jobs.ts";
import { processCity } from "../src/process-city.ts";
import { createBindings, type TestBindings } from "./helpers/bindings.ts";
import { MUNICH } from "./helpers/recordings.ts";
import { testServiceAccount, upstreams, type UpstreamOptions } from "./helpers/upstream.ts";

const NOW = Date.parse("2026-12-06T12:20:00Z");
const H = 3_600_000;
const at = (iso: string) => Date.parse(iso);
const snowingNow = (ms: number) => (ms === at("2026-12-06T11:00:00Z") || ms === at("2026-12-06T12:00:00Z") ? 0.5 : 0);

let b: TestBindings;
beforeAll(async () => {
  b = await createBindings({ FCM_SERVICE_ACCOUNT: testServiceAccount() });
  vi.stubGlobal("fetch", () => {
    throw new Error("network access is not allowed in pipeline tests");
  });
});
afterAll(async () => {
  vi.unstubAllGlobals();
  await b.dispose();
});
beforeEach(async () => {
  clearTokenCache();
  for (const prefix of ["places/", "events/"]) for (const o of (await b.env.PLACES.list({ prefix })).objects) await b.env.PLACES.delete(o.key);
  for (const k of (await b.env.REGISTRY.list()).keys) await b.env.REGISTRY.delete(k.name);
});

async function run(o: UpstreamOptions = {}, opts: { nowMs?: number; areas?: GdacsArea[]; env?: Partial<typeof b.env> } = {}) {
  const up = upstreams(opts.nowMs ?? NOW, o);
  const errors: unknown[] = [];
  const deps = { ...cityJobDeps({ ...b.env, ...opts.env }, up.fetcher, opts.areas ?? []), onPushError: (_c: string, _m: string, e: unknown) => errors.push(e) };
  const result = await processCity(deps, MUNICH, opts.nowMs ?? NOW);
  return { up, result, errors };
}

describe("processCity: first_snow", () => {
  it("publishes the moment, logs it and pushes to the city topic", async () => {
    const { up, result } = await run({ weather: { snow: snowingNow } });
    expect(result.fresh.map((m) => m.type)).toEqual(["first_snow"]);
    expect(result.file.moments).toEqual(result.fresh);
    expect(result.file.moments[0]).toMatchObject({ id: "2867714-first_snow-2026-12-06", severity: "normal" });

    expect(up.pushes).toHaveLength(1);
    expect(up.pushes[0]!.message.topic).toBe("city_2867714");
    expect(up.pushes[0]!.message.data).toEqual({ v: "1", city_id: "2867714", moment_id: "2867714-first_snow-2026-12-06", type: "first_snow", severity: "normal" });

    const log = await loadEventLog(b.env.PLACES, "2867714", NOW);
    expect(log.moments.map((m) => m.id)).toEqual(["2867714-first_snow-2026-12-06"]);
    expect(log.snow).toEqual([{ d: "2026-12-06", cm: 1 }]);
    const stored = JSON.parse(await (await b.env.PLACES.get(placeKey("2867714")))!.text());
    expect(stored.moments).toHaveLength(1);
  });

  it("asks the archive about the last 120 days while the log is young, and stays quiet if it saw snow", async () => {
    const { up, result } = await run({ weather: { snow: snowingNow }, archiveSnowDaysAgo: [40] });
    expect(up.hosts().filter((h) => h === "archive-api.open-meteo.com")).toHaveLength(1);
    expect(result.fresh).toEqual([]);
    expect(up.pushes).toEqual([]);
  });

  it("makes no archive call when it is not snowing", async () => {
    const { up, result } = await run();
    expect(up.hosts()).not.toContain("archive-api.open-meteo.com");
    expect(result.fresh).toEqual([]);
  });

  it("pushes once even when the same refresh is retried or runs again 3 hours later", async () => {
    const first = await run({ weather: { snow: snowingNow } });
    const retry = await run({ weather: { snow: snowingNow } });
    expect(first.up.pushes).toHaveLength(1);
    expect(retry.up.pushes).toHaveLength(0);
    expect(retry.result.file.moments).toHaveLength(1); // still published

    const later = NOW + 3 * H;
    const snowLater = (ms: number) => (ms === at("2026-12-06T14:00:00Z") || ms === at("2026-12-06T15:00:00Z") ? 0.5 : 0);
    const third = await run({ weather: { snow: snowLater } }, { nowMs: later });
    expect(third.up.pushes).toHaveLength(0);
    expect(third.result.file.moments).toHaveLength(1);
  });
});

describe("processCity: forecast rules", () => {
  it("heat wave from the hourly forecast (3 days at 36 C)", async () => {
    const { result, up } = await run({ weather: { temp: () => 36 } });
    expect(result.fresh.map((m) => m.type)).toEqual(["heat_wave"]);
    expect(up.pushes[0]!.message.data.type).toBe("heat_wave");
  });

  it("cold snap and storm together, each its own push", async () => {
    const { result, up } = await run({ weather: { temp: () => -15, gust: (ms) => (ms === at("2026-12-07T05:00:00Z") ? 95 : 20) } });
    expect(result.fresh.map((m) => m.type).sort()).toEqual(["cold_snap", "storm"]);
    expect(up.pushes).toHaveLength(2);
  });

  it("makes exactly one Open-Meteo request per refresh (NFR-004)", async () => {
    const { up } = await run({ weather: { snow: snowingNow, temp: () => 36 } });
    expect(up.hosts().filter((h) => h === "api.open-meteo.com")).toHaveLength(1);
  });

  it("holiday_tomorrow from the days list", async () => {
    // Nager DE 2026 has Christmas Day on 12-25; evaluate on the 24th.
    const eve = at("2026-12-24T12:20:00Z");
    const { result } = await run({}, { nowMs: eve });
    expect(result.fresh.map((m) => m.type)).toEqual(["holiday_tomorrow"]);
  });

  it("hazard_alert from GDACS areas, severe, with high-priority push", async () => {
    const areas: GdacsArea[] = [{ id: "TC-1", level: "red", geometry: { type: "Polygon", coordinates: [[[10, 47], [13, 47], [13, 49], [10, 49], [10, 47]]] } }];
    const { result, up } = await run({}, { areas });
    expect(result.fresh.map((m) => [m.type, m.severity])).toEqual([["hazard_alert", "severe"]]);
    expect(up.pushes[0]!.message.android.priority).toBe("high");
  });
});

describe("processCity: resilience", () => {
  it("a failed push does not lose the moment or fail the job; it is reported", async () => {
    const { result, up, errors } = await run({ weather: { snow: snowingNow }, fcmStatus: () => 500 });
    expect(result.fresh).toHaveLength(1);
    expect(result.pushed).toBe(0);
    expect(errors).toHaveLength(1);
    expect(up.pushes).toEqual([]);
    expect((await loadEventLog(b.env.PLACES, "2867714", NOW)).moments).toHaveLength(1);
  });

  it("without the FCM secret the job still builds and logs, and reports no_credentials", async () => {
    const { result, errors } = await run({ weather: { snow: snowingNow } }, { env: { FCM_SERVICE_ACCOUNT: undefined } });
    expect(result.fresh).toHaveLength(1);
    expect(errors).toHaveLength(1);
    expect((errors[0] as string)).toBe("no_credentials");
  });

  it("with only MET Norway available the place file is rebuilt and earlier moments are kept", async () => {
    await run({ weather: { snow: snowingNow } });
    const later = NOW + 3 * H;
    const { result, up } = await run({ openMeteoDown: true }, { nowMs: later });
    expect(result.file.source).toBe("met-norway");
    expect(result.file.moments).toHaveLength(1);
    expect(up.pushes).toHaveLength(0);
  });

  it("drops moments older than 7 days from the place file", async () => {
    await run({ weather: { snow: snowingNow } });
    const later = NOW + 8 * 24 * H;
    const { result } = await run({}, { nowMs: later });
    expect(result.file.moments).toEqual([]);
  });
});
