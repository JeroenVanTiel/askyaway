import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";
import { placeKey, type CityMeta } from "../src/build.ts";
import { CRON, createScheduled } from "../src/cron/index.ts";
import { earthquakeWatch } from "../src/cron/earthquake.ts";
import { prune } from "../src/cron/prune.ts";
import { QUEUE_BATCH_SIZE, refreshActiveCities } from "../src/cron/refresh.ts";
import { eventLogKey, loadEventLog, saveEventLog, type EventLog } from "../src/event-log.ts";
import { clearTokenCache, createFcmSender } from "../src/fcm.ts";
import { createRouter } from "../src/routes.ts";
import { createBindings, type TestBindings } from "./helpers/bindings.ts";
import { HAMBURG, MUNICH } from "./helpers/recordings.ts";
import { testServiceAccount, upstreams, type UpstreamOptions } from "./helpers/upstream.ts";

const NOW = Date.parse("2026-12-06T12:20:00Z");
const D = 86_400_000;
const dateAgo = (n: number) => new Date(NOW - n * D).toISOString().slice(0, 10);
const cities: Record<string, CityMeta> = { [MUNICH.id]: MUNICH, [HAMBURG.id]: HAMBURG };
const lookup = (id: string) => cities[id] ?? null;
const KM_PER_DEG = (6371 * Math.PI) / 180;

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
  b.queued.length = 0;
  b.batches.length = 0;
  for (const prefix of ["places/", "events/"]) for (const o of (await b.env.PLACES.list({ prefix })).objects) await b.env.PLACES.delete(o.key);
  for (const k of (await b.env.REGISTRY.list()).keys) await b.env.REGISTRY.delete(k.name);
});

const request = (id: string, date: string) => b.env.REGISTRY.put(`req:${id}`, date, { metadata: { d: date } });

describe("refresh_active_cities", () => {
  it("queues exactly the cities requested in the last 7 days, marked as refresh", async () => {
    await request("1", dateAgo(0));
    await request("2", dateAgo(6));
    await request("3", dateAgo(7));
    await request("4", dateAgo(40));
    const r = await refreshActiveCities(b.env, NOW);
    expect(r.queued).toBe(2);
    expect(b.queued.map((m) => m.city_id).sort()).toEqual(["1", "2"]);
    expect(b.queued.every((m) => m.refresh === true && Object.keys(m).sort().join() === "city_id,refresh")).toBe(true);
  });

  it("fans out in batches of at most 100", async () => {
    for (let i = 0; i < 250; i++) await request(String(1000 + i), dateAgo(1));
    await refreshActiveCities(b.env, NOW);
    expect(QUEUE_BATCH_SIZE).toBe(100);
    expect(b.batches).toEqual([100, 100, 50]);
    expect(new Set(b.queued.map((m) => m.city_id)).size).toBe(250);
  });

  it("queues nothing when no city is active", async () => {
    expect(await refreshActiveCities(b.env, NOW)).toEqual({ queued: 0 });
    expect(b.batches).toEqual([]);
  });

  it("the queue consumer rebuilds a refresh message even though the file is fresh, then moments flow", async () => {
    const up = upstreams(NOW, { weather: { temp: () => 37 } });
    const router = createRouter({ lookup, fetcher: up.fetcher, now: () => NOW });
    const acked: string[] = [];
    const msg = (body: object) => ({ body, ack: () => acked.push("ack"), retry: () => acked.push("retry") });

    // A fresh file exists; a plain stale-style message would be skipped.
    await router.queue({ messages: [msg({ city_id: MUNICH.id })] } as never, b.env);
    const before = up.calls.length;
    await router.queue({ messages: [msg({ city_id: MUNICH.id })] } as never, b.env);
    expect(up.calls.length).toBe(before); // fresh: skipped

    await router.queue({ messages: [msg({ city_id: MUNICH.id, refresh: true })] } as never, b.env);
    expect(up.calls.length).toBeGreaterThan(before);
    expect(acked).toEqual(["ack", "ack", "ack"]);
    const file = JSON.parse(await (await b.env.PLACES.get(placeKey(MUNICH.id)))!.text());
    expect(file.moments.map((m: { type: string }) => m.type)).toEqual(["heat_wave"]);
    expect(up.pushes).toHaveLength(1);
  });

  it("retries a refresh message when the build fails", async () => {
    const router = createRouter({ lookup, fetcher: (async () => new Response("down", { status: 503 })) as typeof fetch, now: () => NOW });
    const out: string[] = [];
    await router.queue({ messages: [{ body: { city_id: MUNICH.id, refresh: true }, ack: () => out.push("ack"), retry: () => out.push("retry") }] } as never, b.env);
    expect(out).toEqual(["retry"]);
  });
});

/** USGS feature at `km` north of Munich. */
const quake = (id: string, mag: number, km: number, agoMin: number) => ({
  id,
  properties: { mag, time: NOW - agoMin * 60_000 },
  geometry: { coordinates: [MUNICH.lon, MUNICH.lat + km / KM_PER_DEG, 10] },
});

async function watch(usgs: unknown, o: UpstreamOptions = {}) {
  const up = upstreams(NOW, { usgs, ...o });
  const result = await earthquakeWatch(
    { env: b.env, fetcher: up.fetcher, lookup, sender: createFcmSender({ fetcher: up.fetcher, serviceAccount: b.env.FCM_SERVICE_ACCOUNT }) },
    NOW,
  );
  return { up, result };
}

describe("earthquake_watch", () => {
  async function seedPlaceFile() {
    const up = upstreams(NOW);
    const router = createRouter({ lookup, fetcher: up.fetcher, now: () => NOW });
    await router.fetch(new Request(`https://x.invalid/v1/places/${MUNICH.id}.json`), b.env);
  }

  it("emits a severe moment for an active city inside the radius: place file, log and push", async () => {
    await seedPlaceFile();
    const before = await b.env.PLACES.get(placeKey(MUNICH.id));
    const { up, result } = await watch({ features: [quake("us7000abcd", 5.4, 120, 10)] });
    expect(result).toEqual({ moments: 1, pushed: 1 });

    expect(up.hosts()).toContain("earthquake.usgs.gov");
    expect(up.pushes).toHaveLength(1);
    expect(up.pushes[0]!.message.topic).toBe("city_2867714");
    expect(up.pushes[0]!.message.data).toMatchObject({ type: "earthquake", severity: "severe", moment_id: "2867714-earthquake-2026-12-06-us7000abcd" });
    expect(up.pushes[0]!.message.android.priority).toBe("high");

    const after = await b.env.PLACES.get(placeKey(MUNICH.id));
    const file = JSON.parse(await after!.text());
    expect(file.moments).toHaveLength(1);
    expect(file.moments[0]).toMatchObject({ type: "earthquake", severity: "severe", data: { mag: 5.4, distance_km: 120 } });
    expect(after!.customMetadata?.generated_at).toBe(before!.customMetadata?.generated_at); // freshness unchanged
    expect((await loadEventLog(b.env.PLACES, MUNICH.id, NOW)).moments).toHaveLength(1);
  });

  it("makes no weather call, and nothing for cities that are not active", async () => {
    await request(HAMBURG.id, dateAgo(1)); // far away
    const { up, result } = await watch({ features: [quake("a", 5.4, 120, 10)] });
    expect(result).toEqual({ moments: 0, pushed: 0 }); // Munich is not active
    expect(up.hosts()).toEqual(["earthquake.usgs.gov"]);
  });

  it("does not repeat an event that stays in the hourly feed", async () => {
    await request(MUNICH.id, dateAgo(0));
    const feed = { features: [quake("us1", 5.4, 120, 10)] };
    expect((await watch(feed)).result.moments).toBe(1);
    expect((await watch(feed)).up.pushes).toHaveLength(0);
  });

  it("applies the radius rules and the one-hour window; a second event within 7 days is a new moment", async () => {
    await request(MUNICH.id, dateAgo(0));
    const none = await watch({
      features: [quake("far", 5.0, 151, 5), quake("weak", 3.9, 5, 5), quake("mid", 4.9, 100, 5), quake("old", 6.5, 10, 90), quake("nomag", 0, 1, 1)],
    });
    expect(none.result.moments).toBe(0);
    expect((await watch({ features: [quake("near", 4.0, 49, 5)] })).result.moments).toBe(1);
    expect((await watch({ features: [quake("another", 5.0, 149, 5)] })).result.moments).toBe(1);
  });

  it("ignores malformed features and fails loudly when USGS is down", async () => {
    await request(MUNICH.id, dateAgo(0));
    expect((await watch({ features: [{ id: "x" }, { properties: { mag: 6, time: NOW } }, null].filter(Boolean) })).result.moments).toBe(0);
    const up = upstreams(NOW);
    const down = (async () => new Response("no", { status: 503 })) as typeof fetch;
    await expect(earthquakeWatch({ env: b.env, fetcher: down, lookup, sender: createFcmSender({ fetcher: up.fetcher, serviceAccount: undefined }) }, NOW)).rejects.toThrow();
  });
});

describe("prune", () => {
  const log = (snowDaysAgo: number[]): EventLog => ({
    v: 1,
    first_logged_at: new Date(NOW - 200 * D).toISOString(),
    snow: snowDaysAgo.map((n) => ({ d: dateAgo(n), cm: 1 })),
    moments: [],
  });

  it("removes place file, event log and registry entry of cities idle for 30 days, keeps the rest", async () => {
    for (const [id, ago] of [["idle", 31], ["edge", 30], ["recent", 29]] as const) {
      await request(id, dateAgo(ago));
      await b.env.PLACES.put(placeKey(id), "{}");
      await saveEventLog(b.env.PLACES, id, log([1]), NOW);
    }
    const r = await prune(b.env, NOW);
    expect(r.pruned).toBe(2);
    expect(await b.env.PLACES.get(placeKey("idle"))).toBeNull();
    expect(await b.env.PLACES.get(eventLogKey("idle"))).toBeNull();
    expect(await b.env.REGISTRY.get("req:idle")).toBeNull();
    expect(await b.env.PLACES.get(placeKey("edge"))).toBeNull();
    expect(await b.env.PLACES.get(placeKey("recent"))).not.toBeNull();
    expect(await b.env.PLACES.get(eventLogKey("recent"))).not.toBeNull();
    expect(await b.env.REGISTRY.get("req:recent")).toBe(dateAgo(29));
  });

  it("trims event logs of remaining cities to 130 days", async () => {
    await request("kept", dateAgo(1));
    await b.env.PLACES.put(eventLogKey("kept"), JSON.stringify(log([140, 129, 5])));
    const r = await prune(b.env, NOW);
    expect(r.trimmed).toBe(1);
    const stored = JSON.parse(await (await b.env.PLACES.get(eventLogKey("kept")))!.text()) as EventLog;
    expect(stored.snow.map((s) => s.d)).toEqual([dateAgo(129), dateAgo(5)]);
    expect((await prune(b.env, NOW)).trimmed).toBe(0); // nothing left to trim
  });

  it("is a no-op on an empty registry", async () => {
    expect(await prune(b.env, NOW)).toEqual({ pruned: 0, trimmed: 0 });
  });
});

describe("schedules (spec 7.2)", () => {
  it("wrangler.toml lists exactly the three schedules of the pipeline contract", () => {
    const toml = readFileSync(join(dirname(fileURLToPath(import.meta.url)), "..", "wrangler.toml"), "utf8");
    const crons = /crons\s*=\s*\[([^\]]*)\]/.exec(toml)![1]!.split(",").map((s) => s.trim().replace(/^"|"$/g, ""));
    expect(crons.sort()).toEqual(Object.values(CRON).sort());
    expect(CRON).toEqual({ refresh_active_cities: "0 */3 * * *", earthquake_watch: "*/10 * * * *", prune: "0 3 * * *" });
  });

  it("dispatches each schedule to its job", async () => {
    await request("42", dateAgo(0));
    const up = upstreams(NOW, { usgs: { features: [] } });
    const scheduled = createScheduled({ lookup, fetcher: up.fetcher, now: () => NOW });

    await scheduled({ cron: CRON.refresh_active_cities }, b.env);
    expect(b.queued).toEqual([{ city_id: "42", refresh: true }]);

    await scheduled({ cron: CRON.earthquake_watch }, b.env);
    expect(up.hosts()).toEqual(["earthquake.usgs.gov"]);

    await request("old", dateAgo(60));
    await scheduled({ cron: CRON.prune }, b.env);
    expect(await b.env.REGISTRY.get("req:old")).toBeNull();
    expect(await b.env.REGISTRY.get("req:42")).not.toBeNull();

    const calls = up.calls.length;
    await scheduled({ cron: "1 2 3 4 5" }, b.env);
    expect(up.calls.length).toBe(calls);
  });
});
