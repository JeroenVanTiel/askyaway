import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { gunzipSync } from "node:zlib";
import Ajv2020 from "ajv/dist/2020.js";
import addFormats from "ajv-formats";
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";
import YAML from "yaml";
import { buildAndStore, placeKey, type BuildDeps, type CityMeta } from "../src/build.ts";
import { decodeCityLookup, encodeCityLookup, type CityIndexData } from "../src/city-ids.ts";
import { createRouter, ROUTES, type RouterDeps } from "../src/routes.ts";
import { createBindings, type TestBindings } from "./helpers/bindings.ts";
import { fakeFetch, json, MUNICH, recording } from "./helpers/recordings.ts";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const openapi = YAML.parse(readFileSync(join(root, "schemas", "pipeline-v1.yaml"), "utf8"));
const placeSchema = JSON.parse(readFileSync(join(root, "schemas", "place-file.v1.schema.json"), "utf8"));

const ajv = new Ajv2020({ allErrors: true, strict: false });
addFormats(ajv);
const validatePlace = ajv.compile(placeSchema);
const validateError = ajv.compile(openapi.components.schemas.Error);
const validateHealth = ajv.compile(openapi.components.schemas.Health);

const getOp = openapi.paths["/v1/places/{city_id}.json"].get;
const okHeaders = getOp.responses["200"].headers as Record<string, { schema: { const: string } }>;
const HOUR = 3600_000;
const NOW = Date.parse("2026-12-06T00:50:00Z");
const TODAY = "2026-12-06";

let b: TestBindings;
beforeAll(async () => {
  b = await createBindings();
  vi.stubGlobal("fetch", () => {
    throw new Error("network access is not allowed in pipeline tests");
  });
});
afterAll(async () => {
  vi.unstubAllGlobals();
  await b.dispose();
});

const lookup = (id: string): CityMeta | null => (id === MUNICH.id ? MUNICH : null);

function upstream(weather: () => Response | Promise<Response> = () => json(recording("open-meteo-muenchen.json"))) {
  return fakeFetch((url) => {
    if (url.hostname.endsWith("open-meteo.com")) return weather();
    if (url.hostname === "api.met.no") return json({}, 500);
    const m = /\/PublicHolidays\/(\d{4})\/DE$/.exec(url.pathname);
    return m ? json(recording(`nager-de-${m[1]}.json`)) : json({}, 404);
  });
}

async function clean() {
  b.queued.length = 0;
  for (const prefix of ["places/", ""]) {
    for (const o of (await b.env.PLACES.list({ prefix })).objects) await b.env.PLACES.delete(o.key);
  }
  for (const k of (await b.env.REGISTRY.list()).keys) await b.env.REGISTRY.delete(k.name);
}
beforeEach(clean);

function setup(opts: { weather?: () => Response | Promise<Response>; syncBuildTimeoutMs?: number; now?: number } = {}) {
  const up = upstream(opts.weather);
  const deps: RouterDeps = { lookup, fetcher: up.fetcher, now: () => opts.now ?? NOW, syncBuildTimeoutMs: opts.syncBuildTimeoutMs };
  const router = createRouter(deps);
  const pending: Promise<unknown>[] = [];
  const ctx = { waitUntil: (p: Promise<unknown>) => void pending.push(p) };
  const call = async (path: string, init?: RequestInit) => {
    const res = await router.fetch(new Request(`https://data.example.invalid${path}`, init), b.env, ctx);
    await Promise.all(pending.splice(0));
    return res;
  };
  const buildDeps: BuildDeps = { fetcher: up.fetcher, kv: b.env.REGISTRY, places: b.env.PLACES };
  return { router, call, up, buildDeps };
}

describe("GET /v1/places/{city_id}.json", () => {
  it("fresh object: 200 from storage, no upstream call, no rebuild", async () => {
    const { call, up, buildDeps } = setup();
    await buildAndStore(buildDeps, MUNICH, NOW - HOUR);
    up.calls.length = 0;
    const stored = await (await b.env.PLACES.get(placeKey(MUNICH.id)))!.text();

    const res = await call(`/v1/places/${MUNICH.id}.json`);
    expect(res.status).toBe(200);
    expect(await res.text()).toBe(stored);
    expect(up.calls).toHaveLength(0);
    expect(b.queued).toEqual([]);
  });

  it("stale object: 200 with the old file and a rebuild is enqueued", async () => {
    const { call, up, buildDeps } = setup();
    await buildAndStore(buildDeps, MUNICH, NOW - 4 * HOUR);
    up.calls.length = 0;
    const stored = await (await b.env.PLACES.get(placeKey(MUNICH.id)))!.text();

    const res = await call(`/v1/places/${MUNICH.id}.json`);
    expect(res.status).toBe(200);
    expect(await res.text()).toBe(stored);
    expect(b.queued).toEqual([{ city_id: MUNICH.id }]);
    expect(up.calls).toHaveLength(0);
  });

  it("an object just under 3 hours old is fresh; exactly 3 hours old is stale", async () => {
    const { call, buildDeps } = setup();
    await buildAndStore(buildDeps, MUNICH, NOW - 3 * HOUR + 1000);
    await call(`/v1/places/${MUNICH.id}.json`);
    expect(b.queued).toEqual([]);
    await buildAndStore(buildDeps, MUNICH, NOW - 3 * HOUR);
    await call(`/v1/places/${MUNICH.id}.json`);
    expect(b.queued).toHaveLength(1);
  });

  it("no object: builds synchronously, stores it and returns 200", async () => {
    const { call, up } = setup();
    const res = await call(`/v1/places/${MUNICH.id}.json`);
    expect(res.status).toBe(200);
    const body = await res.json();
    expect(validatePlace(body), JSON.stringify(validatePlace.errors?.slice(0, 3))).toBe(true);
    expect(up.calls.filter((c) => c.url.hostname.endsWith("open-meteo.com"))).toHaveLength(1);
    expect(await (await b.env.PLACES.get(placeKey(MUNICH.id)))!.text()).toBe(JSON.stringify(body));
    expect(b.queued).toEqual([]);
  });

  it("build failure without a stale object: 503 build_failed with Retry-After", async () => {
    const { call } = setup({ weather: () => json({}, 503) });
    // MET (the fallback) also fails in upstream(): both sources down.
    const res = await call(`/v1/places/${MUNICH.id}.json`);
    expect(res.status).toBe(503);
    expect(Number(res.headers.get("retry-after"))).toBeGreaterThan(0);
    const body = await res.json();
    expect(body).toEqual({ error: "build_failed" });
    expect(validateError(body)).toBe(true);
    expect(await b.env.PLACES.get(placeKey(MUNICH.id))).toBeNull();
  });

  it("synchronous build that exceeds the timeout: 503", async () => {
    const { call } = setup({ weather: () => new Promise<Response>(() => {}), syncBuildTimeoutMs: 40 });
    const res = await call(`/v1/places/${MUNICH.id}.json`);
    expect(res.status).toBe(503);
    expect(await res.json()).toEqual({ error: "build_failed" });
  });

  it.each(["abc", "12a", "-5", "1.5", "%20", "0x10", "١٢٣"])("non-numeric id %j: 400 invalid_city_id", async (id) => {
    const { call } = setup();
    const res = await call(`/v1/places/${id}.json`);
    expect(res.status).toBe(400);
    const body = await res.json();
    expect(body).toEqual({ error: "invalid_city_id" });
    expect(validateError(body)).toBe(true);
  });

  it("unknown numeric id: 404 unknown_city and nothing is stored or built", async () => {
    const { call, up } = setup();
    const res = await call("/v1/places/999999999.json");
    expect(res.status).toBe(404);
    const body = await res.json();
    expect(body).toEqual({ error: "unknown_city" });
    expect(validateError(body)).toBe(true);
    expect(up.calls).toHaveLength(0);
    expect((await b.env.REGISTRY.list()).keys).toEqual([]);
  });

  it("sends the headers of the pipeline-v1 contract on 200", async () => {
    const { call } = setup();
    const res = await call(`/v1/places/${MUNICH.id}.json`);
    for (const [name, def] of Object.entries(okHeaders)) {
      expect(res.headers.get(name), name).toBe(def.schema.const);
    }
    expect(res.headers.get("cache-control")).toBe("public, max-age=900, stale-while-revalidate=10800");
    expect(res.headers.get("access-control-allow-origin")).toBe("*");
    expect(res.headers.get("content-type")).toBe("application/json");
  });

  it("answers errors as JSON with CORS and without caching", async () => {
    const { call } = setup();
    for (const path of ["/v1/places/abc.json", "/v1/places/999999999.json"]) {
      const res = await call(path);
      expect(res.headers.get("content-type")).toBe("application/json");
      expect(res.headers.get("access-control-allow-origin")).toBe("*");
      expect(res.headers.get("cache-control")).toBe("no-store");
    }
  });
});

describe("registry and privacy", () => {
  it("stores last_requested_at at date resolution only", async () => {
    const { call } = setup();
    await call(`/v1/places/${MUNICH.id}.json`);
    const keys = (await b.env.REGISTRY.list({ prefix: "req:" })).keys;
    expect(keys.map((k) => k.name)).toEqual([`req:${MUNICH.id}`]);
    expect(await b.env.REGISTRY.get(`req:${MUNICH.id}`)).toBe(TODAY);
  });

  it("keeps the same date when the same city is requested again the same day", async () => {
    const { call } = setup();
    await call(`/v1/places/${MUNICH.id}.json`);
    await call(`/v1/places/${MUNICH.id}.json`);
    expect(await b.env.REGISTRY.get(`req:${MUNICH.id}`)).toBe(TODAY);
  });

  it("does not store or echo anything about the client", async () => {
    const { call } = setup();
    const res = await call(`/v1/places/${MUNICH.id}.json`, {
      headers: { "CF-Connecting-IP": "203.0.113.77", "User-Agent": "SecretAgent/9.9", Cookie: "sid=abc123", "Accept-Language": "nl-NL" },
    });
    const seen: string[] = [];
    for (const k of (await b.env.REGISTRY.list()).keys) seen.push(k.name, (await b.env.REGISTRY.get(k.name)) ?? "");
    for (const o of (await b.env.PLACES.list()).objects) seen.push(o.key, await (await b.env.PLACES.get(o.key))!.text());
    const blob = seen.join("\n") + [...res.headers.entries()].flat().join("\n") + (await res.text());
    for (const secret of ["203.0.113.77", "SecretAgent", "abc123", "nl-NL"]) expect(blob).not.toContain(secret);
    expect(res.headers.get("set-cookie")).toBeNull();
  });
});

describe("POST /v1/checkin/{round}/{question}/{answer}", () => {
  it("adds one per answer and shows the totals in /v1/health", async () => {
    const { call, up } = setup();
    for (const path of ["/v1/checkin/day30/widget/yes", "/v1/checkin/day30/widget/yes", "/v1/checkin/day7/card/no"]) {
      const res = await call(path, { method: "POST" });
      expect(res.status).toBe(204);
      expect(res.headers.get("cache-control")).toBe("no-store");
    }
    const health = (await (await call("/v1/health")).json()) as { checkins: Record<string, number> };
    expect(validateHealth(health), JSON.stringify(validateHealth.errors)).toBe(true);
    expect(health.checkins).toEqual({ "day30.widget.yes": 2, "day7.card.no": 1 });
    expect(up.calls).toHaveLength(0);
  });

  it("stores nothing about the sender and ignores any body", async () => {
    const { call } = setup();
    await call("/v1/checkin/day7/widget/no", {
      method: "POST",
      body: JSON.stringify({ name: "Lena", device: "abc123" }),
      headers: { "CF-Connecting-IP": "203.0.113.77", "User-Agent": "SecretAgent/9.9", "Accept-Language": "nl-NL" },
    });
    const keys = (await b.env.REGISTRY.list()).keys.map((k) => k.name);
    expect(keys).toEqual(["checkin:v1"]);
    const stored = (await b.env.REGISTRY.get("checkin:v1")) ?? "";
    expect(JSON.parse(stored)).toEqual({ "day7.widget.no": 1 });
    for (const secret of ["203.0.113.77", "SecretAgent", "nl-NL", "Lena", "abc123"]) expect(stored).not.toContain(secret);
  });

  it("GET on a check-in path: 405, nothing counted", async () => {
    const { call } = setup();
    const res = await call("/v1/checkin/day7/card/yes");
    expect(res.status).toBe(405);
    expect(res.headers.get("allow")).toBe("POST");
    expect((await b.env.REGISTRY.list()).keys).toEqual([]);
  });

  it.each(["/v1/checkin/day8/card/yes", "/v1/checkin/day7/photo/yes", "/v1/checkin/day7/card/maybe", "/v1/checkin/day7/card"])(
    "unknown answer %s: 404, nothing counted",
    async (path) => {
      const { call } = setup();
      expect((await call(path, { method: "POST" })).status).toBe(404);
      expect((await b.env.REGISTRY.list()).keys).toEqual([]);
    },
  );
});

describe("routes", () => {
  it("has only GET routes, apart from the anonymous check-in", () => {
    expect(ROUTES.length).toBeGreaterThan(0);
    expect(ROUTES.filter((r) => r.method !== "GET").map((r) => r.name)).toEqual(["postCheckin"]);
    // And the contract itself declares no other write operation.
    const writes = Object.entries(openapi.paths as Record<string, Record<string, unknown>>).flatMap(([path, item]) =>
      Object.keys(item).filter((k) => ["post", "put", "patch", "delete"].includes(k)).map((k) => `${k} ${path}`),
    );
    expect(writes).toEqual(["post /v1/checkin/{round}/{question}/{answer}"]);
  });

  it.each(["POST", "PUT", "PATCH", "DELETE"])("%s on either path: 405, body ignored, no side effects", async (method) => {
    const { call, up } = setup();
    for (const path of [`/v1/places/${MUNICH.id}.json`, "/v1/health"]) {
      const res = await call(path, { method, body: JSON.stringify({ city: "x" }) });
      expect(res.status).toBe(405);
      expect(res.headers.get("allow")).toBe("GET");
    }
    expect(up.calls).toHaveLength(0);
    expect((await b.env.REGISTRY.list()).keys).toEqual([]);
    expect((await b.env.PLACES.list()).objects).toEqual([]);
  });

  it("unknown path: 404", async () => {
    const { call } = setup();
    expect((await call("/v1/other")).status).toBe(404);
    expect((await call("/")).status).toBe(404);
  });
});

describe("GET /v1/health", () => {
  it("returns version and counts with the contract's shape", async () => {
    const { call } = setup();
    const empty = await call("/v1/health");
    expect(empty.status).toBe(200);
    expect(empty.headers.get("cache-control")).toBe("no-store");
    const e = (await empty.json()) as Record<string, unknown>;
    expect(validateHealth(e), JSON.stringify(validateHealth.errors)).toBe(true);
    expect(e).toMatchObject({ active_cities_7d: 0, place_files: 0 });

    await call(`/v1/places/${MUNICH.id}.json`);
    const h = (await (await call("/v1/health")).json()) as Record<string, unknown>;
    expect(validateHealth(h)).toBe(true);
    expect(h).toMatchObject({ active_cities_7d: 1, place_files: 1 });
    expect(typeof h.version).toBe("string");
  });

  it("counts a city as active for 7 days of date-resolution entries", async () => {
    const { call } = setup();
    const put = (id: string, date: string) => b.env.REGISTRY.put(`req:${id}`, date, { metadata: { d: date } });
    await put("1", "2026-12-06");
    await put("2", "2026-11-30"); // 6 days ago: active
    await put("3", "2026-11-29"); // 7 days ago: not active
    const h = (await (await call("/v1/health")).json()) as Record<string, unknown>;
    expect(h.active_cities_7d).toBe(2);
  });

  it("reports the deployed version from BUILD_VERSION", async () => {
    const { router } = setup();
    const res = await router.fetch(new Request("https://data.example.invalid/v1/health"), { ...b.env, BUILD_VERSION: "abc1234" });
    expect(((await res.json()) as { version: string }).version).toBe("abc1234");
  });
});

describe("rebuild queue consumer", () => {
  const batch = (...ids: string[]) => ({
    messages: ids.map((city_id) => ({ body: { city_id }, ack: vi.fn(), retry: vi.fn() })),
  });

  it("rebuilds a stale object", async () => {
    const { router, buildDeps } = setup();
    await buildAndStore(buildDeps, MUNICH, NOW - 4 * HOUR);
    const bt = batch(MUNICH.id);
    await router.queue(bt as never, b.env);
    const stored = JSON.parse(await (await b.env.PLACES.get(placeKey(MUNICH.id)))!.text());
    expect(stored.generated_at).toBe("2026-12-06T00:50:00Z");
    expect(bt.messages[0]!.ack).toHaveBeenCalled();
  });

  it("skips an object that was refreshed in the meantime", async () => {
    const { router, buildDeps, up } = setup();
    await buildAndStore(buildDeps, MUNICH, NOW - HOUR);
    up.calls.length = 0;
    await router.queue(batch(MUNICH.id) as never, b.env);
    expect(up.calls).toHaveLength(0);
  });

  it("acks and drops messages for unknown or malformed ids", async () => {
    const { router, up } = setup();
    const bt = batch("999999999", "abc");
    await router.queue(bt as never, b.env);
    expect(up.calls).toHaveLength(0);
    for (const m of bt.messages) expect(m.ack).toHaveBeenCalled();
  });

  it("retries when the build fails", async () => {
    const { router } = setup({ weather: () => json({}, 503) });
    const bt = batch(MUNICH.id);
    await router.queue(bt as never, b.env);
    expect(bt.messages[0]!.retry).toHaveBeenCalled();
    expect(bt.messages[0]!.ack).not.toHaveBeenCalled();
  });
});

describe("city id set derived from the S03 index", () => {
  const index = JSON.parse(gunzipSync(readFileSync(join(root, "data", "city-index.v1.json.gz"))).toString("utf8")) as CityIndexData;
  const lookupBytes = encodeCityLookup(index);
  const find = decodeCityLookup(lookupBytes);

  it("knows every city of the index and reports its size", () => {
    expect(find.size).toBe(index.cities.length);
    expect(find.size).toBeGreaterThan(100_000);
  });

  it("returns the place-file city block for a known id", () => {
    expect(find("2867714")).toEqual({ ...MUNICH, land: "city" });
    expect(find("2911298")).toMatchObject({ name: "Hamburg", country: "DE", admin1: "Hamburg", tz: "Europe/Berlin" });
  });

  it("matches the index row for a sample of ids", () => {
    for (let i = 0; i < index.cities.length; i += 997) {
      const [id, name, , country, admin1, lat, lon, tz] = index.cities[i]!;
      const c = find(String(id));
      expect(c, String(id)).not.toBeNull();
      expect(c).toMatchObject({ id: String(id), name, country, lat, lon, tz: index.tz[tz] });
      expect(c?.admin1).toBe(admin1 === null ? undefined : index.admin1[admin1]);
      expect(c?.land).toBe(["hills", "mountains", "coast", "dunes", "city"][index.cities[i]![9] ?? 0]);
    }
  });

  it("returns null for unknown or malformed ids", () => {
    expect(find("1")).toBeNull();
    expect(find("999999999")).toBeNull();
    expect(find("abc")).toBeNull();
    expect(find("")).toBeNull();
  });

  it("keeps the encoded lookup small", () => {
    // Bundle budget: 3 MB compressed for the whole Worker (the lookup is its largest part).
    expect(lookupBytes.length).toBeLessThan(6_000_000);
  });
});
