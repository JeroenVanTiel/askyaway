import { describe, expect, it } from "vitest";
import { alertsForCity, isGdacsEnabled, loadGdacsAreas, pointInGeometry } from "../src/hazards/gdacs.ts";
import { evaluateRules } from "../src/moments/index.ts";
import { fakeFetch } from "./helpers/recordings.ts";

// Hand-written GeoJSON in the shape the adapter reads (alertlevel + eventid + Polygon geometry).
// No live GDACS recording exists yet; see the note in hazards/gdacs.ts.
const square = (lon0: number, lat0: number, lon1: number, lat1: number) => [[[lon0, lat0], [lon1, lat0], [lon1, lat1], [lon0, lat1], [lon0, lat0]]];
const feed = {
  type: "FeatureCollection",
  features: [
    { type: "Feature", properties: { eventid: 1001, eventtype: "TC", alertlevel: "Orange" }, geometry: { type: "Polygon", coordinates: square(10, 47, 13, 49) } },
    { type: "Feature", properties: { eventid: 1002, eventtype: "FL", alertlevel: "Red" }, geometry: { type: "Polygon", coordinates: square(100, 10, 101, 11) } },
    { type: "Feature", properties: { eventid: 1003, eventtype: "EQ", alertlevel: "Green" }, geometry: { type: "Polygon", coordinates: square(10, 47, 13, 49) } },
    { type: "Feature", properties: { eventid: 1004, eventtype: "TC", alertlevel: "Red" }, geometry: { type: "Point", coordinates: [11.5, 48.1] } },
    {
      type: "Feature",
      properties: { eventid: 1005, eventtype: "VO", alertlevel: "Red" },
      // A square with a hole around Munich-ish (11.5, 48.1)
      geometry: { type: "Polygon", coordinates: [...square(0, 40, 20, 60), [[11, 47.5], [11, 48.5], [12, 48.5], [12, 47.5], [11, 47.5]]] },
    },
  ],
};
const MUNICH = { id: "2867714", lat: 48.1374, lon: 11.5755, tz: "Europe/Berlin" };
const PARIS = { id: "2988507", lat: 48.85, lon: 2.35, tz: "Europe/Paris" };

describe("flag hazards_gdacs", () => {
  it("is off unless explicitly enabled", () => {
    expect(isGdacsEnabled({})).toBe(false);
    expect(isGdacsEnabled({ hazards_gdacs: "" })).toBe(false);
    expect(isGdacsEnabled({ hazards_gdacs: "false" })).toBe(false);
    expect(isGdacsEnabled({ hazards_gdacs: "off" })).toBe(false);
    expect(isGdacsEnabled({ hazards_gdacs: "true" })).toBe(true);
    expect(isGdacsEnabled({ hazards_gdacs: "on" })).toBe(true);
  });

  it("makes no GDACS request when off", async () => {
    const f = fakeFetch(() => Response.json(feed));
    expect(await loadGdacsAreas(f.fetcher, { hazards_gdacs: "false" })).toEqual([]);
    expect(await loadGdacsAreas(f.fetcher, {})).toEqual([]);
    expect(f.calls).toHaveLength(0);
  });

  it("fetches the event list once when on, and keeps only orange and red polygons", async () => {
    const f = fakeFetch(() => Response.json(feed));
    const areas = await loadGdacsAreas(f.fetcher, { hazards_gdacs: "true" });
    expect(f.calls).toHaveLength(1);
    expect(f.calls[0]!.url.hostname).toBe("www.gdacs.org");
    expect(areas.map((a) => a.id).sort()).toEqual(["FL-1002", "TC-1001", "VO-1005"]);
  });

  it("returns no areas when GDACS is down or answers garbage", async () => {
    expect(await loadGdacsAreas(fakeFetch(() => new Response("x", { status: 503 })).fetcher, { hazards_gdacs: "true" })).toEqual([]);
    expect(await loadGdacsAreas(fakeFetch(() => Response.json({ nope: 1 })).fetcher, { hazards_gdacs: "true" })).toEqual([]);
    expect(await loadGdacsAreas((() => Promise.reject(new Error("offline"))) as typeof fetch, { hazards_gdacs: "true" })).toEqual([]);
  });
});

describe("polygon containment", () => {
  const poly = { type: "Polygon" as const, coordinates: square(10, 47, 13, 49) };
  it("contains inside points and rejects outside points", () => {
    expect(pointInGeometry(poly, 11.5, 48)).toBe(true);
    expect(pointInGeometry(poly, 9.9, 48)).toBe(false);
    expect(pointInGeometry(poly, 11.5, 49.5)).toBe(false);
  });
  it("respects holes", () => {
    const holed = { type: "Polygon" as const, coordinates: [...square(0, 40, 20, 60), [[11, 47.5], [11, 48.5], [12, 48.5], [12, 47.5], [11, 47.5]]] };
    expect(pointInGeometry(holed, 5, 50)).toBe(true);
    expect(pointInGeometry(holed, 11.5, 48)).toBe(false);
  });
  it("handles MultiPolygon", () => {
    const multi = { type: "MultiPolygon" as const, coordinates: [square(0, 0, 1, 1), square(10, 10, 11, 11)] };
    expect(pointInGeometry(multi, 10.5, 10.5)).toBe(true);
    expect(pointInGeometry(multi, 5, 5)).toBe(false);
  });
});

describe("orange/red alerts for a city", () => {
  it("returns alerts whose area contains the city, orange or red only", async () => {
    const areas = await loadGdacsAreas(fakeFetch(() => Response.json(feed)).fetcher, { hazards_gdacs: "true" });
    // Munich is inside the orange TC polygon; the green one is dropped; the red VO has a hole around it.
    expect(alertsForCity(areas, MUNICH)).toEqual([{ id: "TC-1001", level: "orange" }]);
    expect(alertsForCity(areas, PARIS)).toEqual([{ id: "VO-1005", level: "red" }]);
    expect(alertsForCity(areas, { lat: -33, lon: 151 })).toEqual([]);
  });

  it("feeds the hazard_alert rule as a severe moment", async () => {
    const areas = await loadGdacsAreas(fakeFetch(() => Response.json(feed)).fetcher, { hazards_gdacs: "true" });
    const out = evaluateRules({
      city: MUNICH,
      nowMs: Date.parse("2026-12-06T12:00:00Z"),
      snowfallLast3hCm: 0,
      noSnowInLast120d: true,
      daily: [],
      maxGustNext24hKmh: 0,
      days: [],
      quakes: [],
      hazards: alertsForCity(areas, MUNICH),
    });
    expect(out.map((m) => [m.type, m.severity])).toEqual([["hazard_alert", "severe"]]);
  });
});
