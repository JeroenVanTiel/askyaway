import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { sunEvents } from "@meanwhile/sky-model";
import Ajv2020 from "ajv/dist/2020.js";
import addFormats from "ajv-formats";
import { afterAll, beforeAll, describe, expect, it, vi } from "vitest";
import { BuildError, buildAndStore, buildPlaceFile, placeKey, type BuildDeps } from "../src/build.ts";
import { generatePlaceFileValidator } from "../scripts/gen-validators.ts";
import { createBindings, type TestBindings } from "./helpers/bindings.ts";
import { fakeFetch, json, MUNICH, recording } from "./helpers/recordings.ts";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const schema = JSON.parse(readFileSync(join(root, "schemas", "place-file.v1.schema.json"), "utf8"));
const en: Record<string, string> = JSON.parse(readFileSync(join(root, "docs", "strings", "en.json"), "utf8"));

// Independent of the Worker's validator: the contract is checked with a fresh Ajv instance.
const ajv = new Ajv2020({ allErrors: true });
addFormats(ajv);
const validate = ajv.compile(schema);

// Matches the recordings: Open-Meteo "current" is 2026-12-06T00:45Z.
const NOW = Date.parse("2026-12-06T00:50:00Z");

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

function routed(overrides: { openMeteo?: () => Response } = {}) {
  return fakeFetch((url) => {
    if (url.hostname.endsWith("open-meteo.com")) return overrides.openMeteo?.() ?? json(recording("open-meteo-muenchen.json"));
    if (url.hostname === "api.met.no") return json(recording("met-norway-muenchen.json"));
    const m = /\/PublicHolidays\/(\d{4})\/DE$/.exec(url.pathname);
    if (m) return json(recording(`nager-de-${m[1]}.json`));
    return json({}, 404);
  });
}

async function deps(overrides: Parameters<typeof routed>[0] = {}): Promise<{ d: BuildDeps; calls: ReturnType<typeof routed>["calls"] }> {
  for (const k of (await b.env.REGISTRY.list({ prefix: "hol:" })).keys) await b.env.REGISTRY.delete(k.name);
  const { fetcher, calls } = routed(overrides);
  return { d: { fetcher, kv: b.env.REGISTRY, places: b.env.PLACES }, calls };
}

describe("built place file", () => {
  it("validates against place-file.v1 and stays under 24000 bytes", async () => {
    const { d } = await deps();
    const { file, body } = await buildPlaceFile(d, MUNICH, NOW);
    expect(validate(file), JSON.stringify(validate.errors?.slice(0, 3))).toBe(true);
    expect(new TextEncoder().encode(body).length).toBeLessThan(24000);
    expect(JSON.parse(body)).toEqual(file);
  });

  it("describes the city and the weather", async () => {
    const { d } = await deps();
    const { file } = await buildPlaceFile(d, MUNICH, NOW);
    expect(file.v).toBe(1);
    expect(file.city).toEqual(MUNICH);
    expect(file.generated_at).toBe("2026-12-06T00:50:00Z");
    expect(file.source).toBe("open-meteo");
    expect(file.now).toMatchObject({ temp_c: -3.7, wmo_code: 45, cloud_cover: 100, is_day: false, summary_key: "wx.fog.none.night" });
    expect(en[file.now.summary_key]).toBeTypeOf("string");
    expect(file.hourly).toHaveLength(48);
    expect(file.moments).toEqual([]);
  });

  it("contains 3 sun days computed with the sky-model package", async () => {
    const { d } = await deps();
    const { file } = await buildPlaceFile(d, MUNICH, NOW);
    expect(file.sun.map((s) => s.date)).toEqual(["2026-12-06", "2026-12-07", "2026-12-08"]);
    const iso = (ms: number | null) => (ms === null ? null : new Date(ms).toISOString().replace(/\.\d{3}Z$/, "Z"));
    for (const s of file.sun) {
      const [y, m, day] = s.date.split("-").map(Number) as [number, number, number];
      // The local mean solar day of the date: its midnight is lon/15 hours from UTC midnight.
      const ms = (Date.UTC(y, m - 1, day) / 86_400_000 + 0.5 - MUNICH.lon / 360) * 86_400_000;
      const ev = sunEvents(MUNICH.lat, MUNICH.lon, ms);
      expect(s).toEqual({ date: s.date, sunrise: iso(ev.sunrise), sunset: iso(ev.sunset), polar: ev.polar });
      expect(s.sunrise).not.toBeNull();
    }
  });

  it("reports polar night with null sunrise and sunset", async () => {
    const { d } = await deps();
    const tromso = { id: "3137469", name: "Tromsø", country: "NO", admin1: "Troms", lat: 69.6496, lon: 18.957, tz: "Europe/Oslo" };
    const { file } = await buildPlaceFile(d, tromso, NOW);
    expect(file.sun[0]).toEqual({ date: "2026-12-06", sunrise: null, sunset: null, polar: "night" });
    expect(validate(file)).toBe(true);
  });

  it("includes the days for the city's subdivision", async () => {
    const { d } = await deps();
    const { file } = await buildPlaceFile(d, MUNICH, NOW);
    expect(file.days.find((x) => x.date === "2027-01-06")?.name_key).toBe("day.epiphany");
  });

  it("includes attribution for every source used", async () => {
    const { d } = await deps();
    const { file } = await buildPlaceFile(d, MUNICH, NOW);
    expect(file.attribution).toEqual(
      expect.arrayContaining([
        "Weather data by Open-Meteo.com (CC BY 4.0)",
        "GeoNames (CC BY 4.0)",
        "Public holidays by Nager.Date (MIT)",
      ]),
    );
    expect(file.attribution?.some((a) => a.includes("MET Norway"))).toBe(false);
  });

  it("credits MET Norway instead when the fallback was used", async () => {
    const { d } = await deps({ openMeteo: () => json({}, 503) });
    const { file } = await buildPlaceFile(d, MUNICH, NOW);
    expect(file.source).toBe("met-norway");
    expect(file.attribution).toContain("Weather data by MET Norway (CC BY 4.0)");
    expect(file.attribution?.some((a) => a.includes("Open-Meteo"))).toBe(false);
    expect(validate(file)).toBe(true);
  });

  it("makes exactly one weather call per build", async () => {
    const { d, calls } = await deps();
    await buildPlaceFile(d, MUNICH, NOW);
    expect(calls.filter((c) => c.url.hostname.endsWith("open-meteo.com"))).toHaveLength(1);
    expect(calls.filter((c) => c.url.hostname === "api.met.no")).toHaveLength(0);
  });
});

describe("store", () => {
  it("writes places/<id>.json to R2 as JSON", async () => {
    const { d } = await deps();
    await buildAndStore(d, MUNICH, NOW);
    const obj = await b.env.PLACES.get(placeKey(MUNICH.id));
    expect(placeKey(MUNICH.id)).toBe("places/2867714.json");
    expect(obj?.httpMetadata?.contentType).toBe("application/json");
    expect(validate(JSON.parse((await obj?.text()) ?? "null"))).toBe(true);
  });

  it("keeps the moments of the previous file on a rebuild", async () => {
    const { d } = await deps();
    const moment = { id: "first_snow-2867714-20261201", type: "first_snow", severity: "normal", at: "2026-12-01T10:00:00Z" };
    await buildAndStore(d, MUNICH, NOW, [moment as never]);
    await buildAndStore(d, MUNICH, NOW + 3 * 3600_000);
    const stored = JSON.parse((await (await b.env.PLACES.get(placeKey(MUNICH.id)))!.text()) as string);
    expect(stored.moments).toEqual([moment]);
  });

  it("aborts without writing when validation fails", async () => {
    const { d } = await deps({
      openMeteo: () => {
        const bad = recording("open-meteo-muenchen.json") as { current: { cloud_cover: number } };
        bad.current.cloud_cover = 150; // schema maximum is 100
        return json(bad);
      },
    });
    await b.env.PLACES.delete(placeKey(MUNICH.id));
    await expect(buildAndStore(d, MUNICH, NOW)).rejects.toMatchObject({ code: "invalid" });
    expect(await b.env.PLACES.get(placeKey(MUNICH.id))).toBeNull();
  });

  it("leaves the previous file untouched when a rebuild fails", async () => {
    const { d } = await deps();
    await buildAndStore(d, MUNICH, NOW);
    const before = await (await b.env.PLACES.get(placeKey(MUNICH.id)))!.text();
    const { d: broken } = await deps({ openMeteo: () => json({}, 503) });
    broken.fetcher = (async (input: RequestInfo | URL) => {
      const url = new URL(typeof input === "string" ? input : input instanceof URL ? input.href : input.url);
      return url.hostname.includes("date.nager.at") ? json([]) : json({}, 500);
    }) as typeof fetch;
    await expect(buildAndStore(broken, MUNICH, NOW + 3600_000)).rejects.toMatchObject({ code: "weather_unavailable" });
    expect(await (await b.env.PLACES.get(placeKey(MUNICH.id)))!.text()).toBe(before);
  });

  it("aborts when the file would exceed 24000 bytes", async () => {
    const { d } = await deps();
    const many = Array.from({ length: 400 }, (_, i) => ({
      id: `storm-2867714-${i}`,
      type: "storm",
      severity: "normal",
      at: "2026-12-05T10:00:00Z",
    }));
    await b.env.PLACES.delete(placeKey(MUNICH.id));
    const err = await buildAndStore(d, MUNICH, NOW, many as never).catch((e) => e);
    expect(err).toBeInstanceOf(BuildError);
    expect(err.code).toBe("too_large");
    expect(await b.env.PLACES.get(placeKey(MUNICH.id))).toBeNull();
  });
});

describe("generated validator", () => {
  it("is up to date with schemas/place-file.v1.schema.json", () => {
    const committed = readFileSync(join(root, "pipeline", "src", "generated", "validate-place-file.js"), "utf8");
    expect(committed).toBe(generatePlaceFileValidator(schema));
  });
});
