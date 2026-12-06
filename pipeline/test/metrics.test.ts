import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import Ajv2020 from "ajv/dist/2020.js";
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";
import YAML from "yaml";
import type { CityMeta } from "../src/build.ts";
import { CRON, createScheduled } from "../src/cron/index.ts";
import { classifyUpstream, createMetrics, metricsKey, readUpstreamCalls } from "../src/metrics.ts";
import { createRouter } from "../src/routes.ts";
import { createBindings, type TestBindings } from "./helpers/bindings.ts";
import { MUNICH } from "./helpers/recordings.ts";
import { testServiceAccount, upstreams } from "./helpers/upstream.ts";

const NOW = Date.parse("2026-12-06T12:20:00Z");
const lookup = (id: string): CityMeta | null => (id === MUNICH.id ? MUNICH : null);

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const spec = YAML.parse(readFileSync(join(root, "schemas", "pipeline-v1.yaml"), "utf8"));
const validateHealth = new Ajv2020({ strict: false }).compile(spec.components.schemas.Health);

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
  for (const o of (await b.env.PLACES.list()).objects) await b.env.PLACES.delete(o.key);
  for (const k of (await b.env.REGISTRY.list()).keys) await b.env.REGISTRY.delete(k.name);
});

const health = async (router: ReturnType<typeof createRouter>) => (await (await router.fetch(new Request("https://x.invalid/v1/health"), b.env)).json()) as Record<string, any>;

describe("classification", () => {
  it("names the upstream by host and ignores everything else", () => {
    const c = (u: string) => classifyUpstream(new URL(u));
    expect(c("https://api.open-meteo.com/v1/forecast?x=1")).toBe("open_meteo");
    expect(c("https://customer-api.open-meteo.com/v1/forecast")).toBe("open_meteo");
    expect(c("https://archive-api.open-meteo.com/v1/archive")).toBe("open_meteo_archive");
    expect(c("https://api.met.no/weatherapi/locationforecast/2.0/compact")).toBe("met_norway");
    expect(c("https://date.nager.at/api/v3/PublicHolidays/2026/DE")).toBe("nager");
    expect(c("https://earthquake.usgs.gov/feed")).toBe("usgs");
    expect(c("https://www.gdacs.org/x")).toBe("gdacs");
    expect(c("https://fcm.googleapis.com/v1/projects/p/messages:send")).toBe("fcm");
    expect(c("https://oauth2.googleapis.com/token")).toBe("google_oauth");
    expect(c("https://example.invalid/")).toBeNull();
  });
});

describe("counters", () => {
  it("counts calls through the wrapped fetch and flushes one daily aggregate to KV", async () => {
    const up = upstreams(NOW);
    const m = createMetrics(b.env.REGISTRY, up.fetcher, NOW);
    await m.fetch("https://api.open-meteo.com/v1/forecast?latitude=1");
    await m.fetch(new URL("https://api.open-meteo.com/v1/forecast?latitude=2"));
    await m.fetch("https://api.met.no/weatherapi/locationforecast/2.0/compact?lat=1&lon=1");
    await m.flush();
    expect(metricsKey(NOW)).toBe("metrics:2026-12-06");
    expect(JSON.parse((await b.env.REGISTRY.get("metrics:2026-12-06"))!)).toEqual({ open_meteo: 2, met_norway: 1 });
    expect(await readUpstreamCalls(b.env.REGISTRY, NOW)).toEqual({ open_meteo: 2, met_norway: 1 });
  });

  it("adds to what earlier invocations stored, and starts fresh each UTC day", async () => {
    for (let i = 0; i < 2; i++) {
      const m = createMetrics(b.env.REGISTRY, upstreams(NOW).fetcher, NOW);
      await m.fetch("https://api.open-meteo.com/v1/forecast");
      await m.flush();
    }
    expect(await readUpstreamCalls(b.env.REGISTRY, NOW)).toEqual({ open_meteo: 2 });
    expect(await readUpstreamCalls(b.env.REGISTRY, NOW + 86_400_000)).toEqual({});
  });

  it("counts failed calls too (they cost quota), and still rethrows", async () => {
    const m = createMetrics(b.env.REGISTRY, (async () => Promise.reject(new Error("offline"))) as typeof fetch, NOW);
    await expect(m.fetch("https://api.open-meteo.com/v1/forecast")).rejects.toThrow("offline");
    await m.flush();
    expect(await readUpstreamCalls(b.env.REGISTRY, NOW)).toEqual({ open_meteo: 1 });
  });

  it("writes nothing when nothing was called, and swallows KV errors", async () => {
    const m = createMetrics(b.env.REGISTRY, upstreams(NOW).fetcher, NOW);
    await m.flush();
    expect(await b.env.REGISTRY.get(metricsKey(NOW))).toBeNull();

    const broken = { get: async () => null, put: async () => Promise.reject(new Error("429")) } as never;
    const m2 = createMetrics(broken, upstreams(NOW).fetcher, NOW);
    await m2.fetch("https://api.open-meteo.com/v1/forecast");
    await expect(m2.flush()).resolves.toBeUndefined();
  });

  it("stores only aggregate numbers: no city, no client, no URL", async () => {
    const m = createMetrics(b.env.REGISTRY, upstreams(NOW).fetcher, NOW);
    await m.fetch(`https://api.open-meteo.com/v1/forecast?latitude=${MUNICH.lat}&longitude=${MUNICH.lon}`);
    await m.flush();
    const raw = (await b.env.REGISTRY.get(metricsKey(NOW)))!;
    expect(raw).not.toContain(String(MUNICH.lat));
    expect(Object.values(JSON.parse(raw)).every((v) => Number.isInteger(v))).toBe(true);
  });
});

describe("/v1/health upstream_calls_today", () => {
  it("is present, empty on a quiet day, and valid against the contract", async () => {
    const router = createRouter({ lookup, fetcher: upstreams(NOW).fetcher, now: () => NOW });
    const h = await health(router);
    expect(validateHealth(h), JSON.stringify(validateHealth.errors)).toBe(true);
    expect(h.upstream_calls_today).toEqual({});
  });

  it("counts a synchronous place build: one weather call and the holiday lookups (NFR-004)", async () => {
    const up = upstreams(NOW);
    const router = createRouter({ lookup, fetcher: up.fetcher, now: () => NOW });
    const wait: Promise<unknown>[] = [];
    const res = await router.fetch(new Request(`https://x.invalid/v1/places/${MUNICH.id}.json`), b.env, { waitUntil: (p: Promise<unknown>) => wait.push(p) } as never);
    expect(res.status).toBe(200);
    await Promise.all(wait);
    const h = await health(router);
    expect(validateHealth(h)).toBe(true);
    expect(h.upstream_calls_today.open_meteo).toBe(1);
    expect(h.upstream_calls_today.nager).toBeGreaterThanOrEqual(1);
    expect(h.upstream_calls_today.met_norway).toBeUndefined();
    expect(h.upstream_calls_today).toEqual(Object.fromEntries(Object.entries(up.hosts().reduce<Record<string, number>>((acc, host) => ((acc[host] = (acc[host] ?? 0) + 1), acc), {})).map(([host, n]) => [host === "api.open-meteo.com" ? "open_meteo" : "nager", n])));
  });

  it("counts queue refreshes and cron jobs", async () => {
    const up = upstreams(NOW, { usgs: { features: [] } });
    const router = createRouter({ lookup, fetcher: up.fetcher, now: () => NOW });
    await router.queue({ messages: [{ body: { city_id: MUNICH.id, refresh: true }, ack() {}, retry() {} }] } as never, b.env);
    await createScheduled({ lookup, fetcher: up.fetcher, now: () => NOW })({ cron: CRON.earthquake_watch }, b.env);
    const calls = await readUpstreamCalls(b.env.REGISTRY, NOW);
    expect(calls.open_meteo).toBe(1);
    expect(calls.usgs).toBe(1);
    expect(calls.nager).toBeGreaterThanOrEqual(1);
    expect(h(calls)).toBe(true);
  });
});

const h = (calls: Record<string, number>) => validateHealth({ version: "x", active_cities_7d: 0, place_files: 0, upstream_calls_today: calls });
