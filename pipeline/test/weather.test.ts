import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { afterAll, beforeAll, describe, expect, it, vi } from "vitest";
import { summaryKey } from "../src/summary-key.ts";
import { DEFAULT_MET_USER_AGENT, fetchWeather, parseMet, parseOpenMeteo, WeatherUnavailableError } from "../src/weather/index.ts";
import { fakeFetch, json, MUNICH, recording } from "./helpers/recordings.ts";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const en: Record<string, string> = JSON.parse(readFileSync(join(root, "docs", "strings", "en.json"), "utf8"));

beforeAll(() => {
  vi.stubGlobal("fetch", () => {
    throw new Error("network access is not allowed in pipeline tests");
  });
});
afterAll(() => {
  vi.unstubAllGlobals();
});

const omRecording = recording("open-meteo-muenchen.json");
const metRecording = recording("met-norway-muenchen.json");

describe("normalised shape", () => {
  const om = parseOpenMeteo(omRecording);
  const met = parseMet(metRecording, MUNICH);

  it("maps the Open-Meteo recording", () => {
    expect(om.source).toBe("open-meteo");
    expect(om.now).toEqual({
      temp_c: -3.7,
      wmo_code: 45,
      cloud_cover: 100,
      precip_mm: 0,
      snowfall_cm: 0,
      wind_gust_kmh: 11.9,
      is_day: false,
    });
    expect(om.hourly).toHaveLength(48);
    expect(om.hourly[0]?.t).toBe("2026-12-06T00:00:00Z");
    expect(om.hourly[47]?.t).toBe("2026-12-07T23:00:00Z");
  });

  it("maps the MET Norway recording", () => {
    expect(met.source).toBe("met-norway");
    expect(met.now.temp_c).toBe(-5);
    expect(met.now.wmo_code).toBe(3); // symbol "cloudy"
    expect(met.now.cloud_cover).toBe(99);
    expect(met.now.precip_mm).toBe(0);
    expect(met.now.is_day).toBe(false); // computed with the sky-model sun position
    expect(met.hourly).toHaveLength(48);
    expect(met.hourly[0]?.t).toBe("2026-12-06T00:00:00Z");
  });

  it("gives both sources the same fields and types", () => {
    const required = ["temp_c", "wmo_code", "cloud_cover", "precip_mm", "snowfall_cm", "is_day"];
    for (const w of [om, met]) {
      for (const k of required) expect(w.now, `${w.source} now.${k}`).toHaveProperty(k);
      for (const h of w.hourly) {
        expect(Object.keys(h).sort()).toEqual(["cloud_cover", "precip_mm", "snowfall_cm", "t", "temp_c", "wmo_code"]);
        expect(Number.isInteger(h.cloud_cover) && Number.isInteger(h.wmo_code)).toBe(true);
        expect(h.t).toMatch(/^\d{4}-\d\d-\d\dT\d\d:00:00Z$/);
      }
    }
    // MET compact has no gust field; it is the only optional difference.
    expect(Object.keys(met.now).filter((k) => !(k in om.now))).toEqual([]);
    expect(Object.keys(om.now).filter((k) => !(k in met.now))).toEqual(["wind_gust_kmh"]);
  });

  it("rejects a response with fewer than 48 hourly entries", () => {
    const short = structuredClone(omRecording) as { hourly: Record<string, unknown[]> };
    for (const k of Object.keys(short.hourly)) short.hourly[k] = short.hourly[k]!.slice(0, 20);
    expect(() => parseOpenMeteo(short)).toThrow();
  });
});

describe("fetchWeather", () => {
  const okHandler = (url: URL) =>
    url.hostname === "api.met.no" ? json(metRecording) : json(omRecording);

  it("makes exactly one upstream call when Open-Meteo answers", async () => {
    const { fetcher, calls } = fakeFetch(okHandler);
    const w = await fetchWeather(fetcher, MUNICH);
    expect(w.source).toBe("open-meteo");
    expect(calls).toHaveLength(1);
    expect(calls[0]?.url.hostname).toBe("api.open-meteo.com");
    expect(calls[0]?.url.searchParams.get("latitude")).toBe("48.1374");
    expect(calls[0]?.url.searchParams.has("apikey")).toBe(false);
  });

  it("uses the commercial endpoint only when a key is configured", async () => {
    const { fetcher, calls } = fakeFetch(okHandler);
    await fetchWeather(fetcher, MUNICH, { openMeteoKey: "test-key-not-real" });
    expect(calls[0]?.url.hostname).toBe("customer-api.open-meteo.com");
    expect(calls[0]?.url.searchParams.get("apikey")).toBe("test-key-not-real");
  });

  it("falls back to MET Norway on a 5xx, with the identifying User-Agent", async () => {
    const { fetcher, calls } = fakeFetch((url) => (url.hostname === "api.met.no" ? json(metRecording) : json({}, 503)));
    const w = await fetchWeather(fetcher, MUNICH);
    expect(w.source).toBe("met-norway");
    expect(calls.map((c) => c.url.hostname)).toEqual(["api.open-meteo.com", "api.met.no"]);
    expect(calls[1]?.headers.get("user-agent")).toBe("ASkyAway/0.1 (+https://example.invalid/contact)");
    expect(DEFAULT_MET_USER_AGENT).toBe("ASkyAway/0.1 (+https://example.invalid/contact)");
    expect(calls[1]?.url.searchParams.get("lat")).toBe("48.1374");
    expect(calls[1]?.url.searchParams.get("lon")).toBe("11.5755");
  });

  it("uses the User-Agent from configuration", async () => {
    const { fetcher, calls } = fakeFetch((url) => (url.hostname === "api.met.no" ? json(metRecording) : json({}, 500)));
    await fetchWeather(fetcher, MUNICH, { metUserAgent: "ASkyAway/9 (+https://example.invalid/other)" });
    expect(calls[1]?.headers.get("user-agent")).toBe("ASkyAway/9 (+https://example.invalid/other)");
  });

  it("falls back on a timeout", async () => {
    const { fetcher, calls } = fakeFetch((url, init) =>
      url.hostname === "api.met.no"
        ? json(metRecording)
        : new Promise<Response>((_resolve, reject) => {
            init?.signal?.addEventListener("abort", () => reject(init.signal?.reason));
          }),
    );
    const w = await fetchWeather(fetcher, MUNICH, { timeoutMs: 25 });
    expect(w.source).toBe("met-norway");
    expect(calls).toHaveLength(2);
  });

  it("falls back on a network error, a 429 and an unparseable body", async () => {
    for (const bad of [
      () => {
        throw new TypeError("fetch failed");
      },
      () => json({ error: true, reason: "rate limited" }, 429),
      () => json({ unexpected: "shape" }),
    ]) {
      const { fetcher } = fakeFetch((url) => (url.hostname === "api.met.no" ? json(metRecording) : bad()));
      expect((await fetchWeather(fetcher, MUNICH)).source).toBe("met-norway");
    }
  });

  it("throws when both sources fail, after one call each", async () => {
    const { fetcher, calls } = fakeFetch(() => json({}, 502));
    await expect(fetchWeather(fetcher, MUNICH)).rejects.toBeInstanceOf(WeatherUnavailableError);
    expect(calls).toHaveLength(2);
  });
});

describe("summary_key", () => {
  it("covers every WMO code 0-99 for day and night with a key that exists in en.json", () => {
    for (let code = 0; code <= 99; code++) {
      for (const isDay of [true, false]) {
        const key = summaryKey(code, isDay);
        expect(en[key], `WMO ${code} isDay=${isDay} -> ${key}`).toBeTypeOf("string");
        expect(key.endsWith(isDay ? ".day" : ".night")).toBe(true);
      }
    }
  });

  it("names wind and storm for dry weather at the sky's gust thresholds", () => {
    expect(summaryKey(0, true, 49.9)).toBe("wx.clear.none.day");
    expect(summaryKey(0, true, 50)).toBe("wx.windy.none.day");
    expect(summaryKey(2, false, 70)).toBe("wx.windy.none.night");
    expect(summaryKey(3, true, 89.9)).toBe("wx.windy.none.day");
    expect(summaryKey(3, false, 90)).toBe("wx.storm.none.night");
    expect(summaryKey(1, true, undefined)).toBe("wx.clear.none.day");
    for (const [code, key] of [[45, "fog"], [63, "rain"], [73, "snow"], [95, "thunderstorm"]] as const) {
      expect(summaryKey(code, true, 120)).toContain(`wx.${key}.`);
    }
    for (const gust of [60, 100]) for (const isDay of [true, false]) expect(en[summaryKey(0, isDay, gust)]).toBeTypeOf("string");
  });

  it("maps representative codes", () => {
    expect(summaryKey(0, true)).toBe("wx.clear.none.day");
    expect(summaryKey(1, false)).toBe("wx.clear.none.night");
    expect(summaryKey(2, false)).toBe("wx.partly_cloudy.none.night");
    expect(summaryKey(3, true)).toBe("wx.overcast.none.day");
    expect(summaryKey(45, true)).toBe("wx.fog.none.day");
    expect(summaryKey(48, false)).toBe("wx.fog.none.night");
    expect(summaryKey(51, true)).toBe("wx.drizzle.light.day");
    expect(summaryKey(55, true)).toBe("wx.drizzle.heavy.day");
    expect(summaryKey(61, false)).toBe("wx.rain.light.night");
    expect(summaryKey(63, true)).toBe("wx.rain.moderate.day");
    expect(summaryKey(65, true)).toBe("wx.rain.heavy.day");
    expect(summaryKey(80, true)).toBe("wx.rain.light.day");
    expect(summaryKey(82, false)).toBe("wx.rain.heavy.night");
    expect(summaryKey(71, false)).toBe("wx.snow.light.night");
    expect(summaryKey(73, true)).toBe("wx.snow.moderate.day");
    expect(summaryKey(75, true)).toBe("wx.snow.heavy.day");
    expect(summaryKey(95, false)).toBe("wx.thunderstorm.none.night");
    expect(summaryKey(99, true)).toBe("wx.thunderstorm.none.day");
  });

  it("falls back to an existing key for a code outside 0-99", () => {
    expect(en[summaryKey(-1, true)]).toBeTypeOf("string");
    expect(en[summaryKey(1000, false)]).toBeTypeOf("string");
  });
});
