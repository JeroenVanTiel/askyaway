import { describe, expect, it } from "vitest";
import { readFileSync } from "node:fs";
import { computeSky } from "@askyaway/sky-model";
import { cardView, formatLocalTime, loadPlace, parseCityId, skyForPlace, type PlaceFile } from "./place.ts";
import { pickLocale } from "./i18n.ts";
import { placeFileUrl } from "./config.ts";

const cebu = JSON.parse(readFileSync(new URL("../../../fixtures/place-files/cebu.json", import.meta.url), "utf8")) as PlaceFile;
const NOW = new Date("2026-11-29T15:30:00Z"); // 23:30 in Manila

const strings = {
  "wx.partly_cloudy.none.night": "Partly cloudy tonight",
  "web.card.label": "{city}, {time}, {temp}, {summary}",
};

describe("parseCityId", () => {
  it("reads the numeric id from /s/<id>/", () => {
    expect(parseCityId("/s/1717512/")).toBe("1717512");
    expect(parseCityId("/s/1717512")).toBe("1717512");
  });
  it("rejects anything that is not digits, so nothing odd reaches the data host", () => {
    for (const p of ["/s/", "/s/abc/", "/s/12ab/", "/s/../x/", "/s/1/2/", "/", "/en/"]) expect(parseCityId(p), p).toBeNull();
  });
});

describe("pickLocale", () => {
  it("picks nl for Dutch browsers and en for everything else", () => {
    expect(pickLocale(["nl-NL", "en"])).toBe("nl");
    expect(pickLocale(["nl"])).toBe("nl");
    expect(pickLocale(["en-US"])).toBe("en");
    expect(pickLocale(["de-DE", "nl"])).toBe("en");
    expect(pickLocale([])).toBe("en");
  });
});

describe("formatLocalTime", () => {
  it("shows 24-hour time in the city's own time zone", () => {
    expect(formatLocalTime(NOW, "Asia/Manila", "en")).toBe("23:30");
    expect(formatLocalTime(NOW, "Europe/Amsterdam", "nl")).toBe("16:30");
    // Los Angeles, not Vancouver: British Columbia moved to permanent UTC-7 in newer tz data.
    expect(formatLocalTime(new Date("2026-11-29T00:05:00Z"), "America/Los_Angeles", "en")).toBe("16:05");
  });
});

describe("skyForPlace", () => {
  it("is computeSky on the place's coordinates, the given time and the current conditions", () => {
    const sky = skyForPlace(cebu, NOW);
    expect(sky).toEqual(
      computeSky({
        lat: cebu.city.lat,
        lon: cebu.city.lon,
        time_utc: NOW.toISOString(),
        cloud_cover: cebu.now.cloud_cover,
        precip_mm: cebu.now.precip_mm ?? 0,
        snowfall_cm: cebu.now.snowfall_cm ?? 0,
        wmo_code: cebu.now.wmo_code,
        wind_gust_kmh: cebu.now.wind_gust_kmh,
      }),
    );
  });
  it("feeds the current gusts to the sky: wind from 50 km/h, storm from 90 (spec 8.3)", () => {
    const gusty = (kmh: number | undefined): PlaceFile => ({ ...cebu, now: { ...cebu.now, wind_gust_kmh: kmh } });
    expect(skyForPlace(gusty(undefined), NOW)).toEqual(skyForPlace(gusty(0), NOW));
    expect(skyForPlace(gusty(60), NOW).overlays).toContain("wind");
    expect(skyForPlace(gusty(95), NOW).overlays).toContain("storm");
  });
});

describe("cardView", () => {
  it("builds city, local time, temperature, summary and an accessible label", () => {
    const view = cardView(cebu, NOW, "en", strings);
    expect(view.city).toBe("Cebu City");
    expect(view.region).toBe("Central Visayas, PH");
    expect(view.time).toBe("23:30");
    expect(view.temp).toMatch(/25/);
    expect(view.summary).toBe("Partly cloudy tonight");
    expect(view.label).toBe(`Cebu City, 23:30, ${view.temp}, Partly cloudy tonight`);
    expect(view.sky).toEqual(skyForPlace(cebu, NOW));
  });

  it("gives the weekday in the city's own time zone for the bottom line, capitalised", () => {
    expect(cardView(cebu, NOW, "en", strings).weekday).toBe("Sunday");
    expect(cardView(cebu, NOW, "nl", strings).weekday).toBe("Zondag");
    // 16:30 UTC is already Monday 00:30 in Cebu (UTC+8).
    expect(cardView(cebu, new Date("2026-11-29T16:30:00Z"), "en", strings).weekday).toBe("Monday");
  });

  it("omits the summary when its key is unknown instead of throwing", () => {
    const view = cardView({ ...cebu, now: { ...cebu.now, summary_key: "wx.unknown.none.day" } }, NOW, "en", strings);
    expect(view.summary).toBe("");
  });
});

describe("loadPlace", () => {
  const respond = (status: number, body: unknown = {}) => async () => new Response(JSON.stringify(body), { status });

  it("fetches /v1/places/<id>.json from the configured data host", async () => {
    let url = "";
    await loadPlace(async (u) => { url = String(u); return new Response(JSON.stringify(cebu)); }, "1717512");
    expect(url).toBe(placeFileUrl("1717512"));
    expect(url).toMatch(/\/v1\/places\/1717512\.json$/);
  });

  it("returns ok with the place file", async () => {
    expect(await loadPlace(respond(200, cebu), "1717512")).toEqual({ status: "ok", place: cebu });
  });

  it("maps 404 and 400 to not_found", async () => {
    expect(await loadPlace(respond(404), "999")).toEqual({ status: "not_found" });
    expect(await loadPlace(respond(400), "999")).toEqual({ status: "not_found" });
  });

  it("maps server and network failures to error", async () => {
    expect(await loadPlace(respond(500), "1")).toEqual({ status: "error" });
    expect(await loadPlace(async () => { throw new TypeError("offline"); }, "1")).toEqual({ status: "error" });
  });

  it("treats a 200 that is not a v1 place file as error", async () => {
    expect(await loadPlace(respond(200, { hello: "world" }), "1")).toEqual({ status: "error" });
  });
});
