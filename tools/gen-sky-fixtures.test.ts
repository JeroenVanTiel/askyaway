// Checks the sky fixtures (the 12 of spec 8.4 plus the wind, storm and heat cases): all names present, schema-valid, regenerated output
// identical to the committed files, and each case genuinely exercises its named condition.
// astronomy-engine (devDependency, independent of the model) supplies sunrise and full moon.
import { readdirSync, readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import * as Astronomy from "astronomy-engine";
import Ajv2020 from "ajv/dist/2020.js";
import addFormats from "ajv-formats";
import { describe, expect, it } from "vitest";
import { buildAll, CASES } from "./gen-sky-fixtures.ts";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const dir = join(root, "fixtures", "sky");

const REQUIRED = [
  "cebu_night_rain",
  "krakow_dusk_snow",
  "paramaribo_noon_clear",
  "vancouver_sunrise_fog",
  "tromso_polar_night",
  "tromso_midnight_sun",
  "amsterdam_overcast_day",
  "dubai_golden_hour",
  "sydney_clear_night_full_moon",
  "reykjavik_civil_twilight",
  "lagos_heavy_rain_day",
  "quito_equator_noon",
];
// Wind and storm cases (spec 0.2.5). Spec 8.4 asks for at least the 12 above.
const WIND = ["amsterdam_windy_day", "wellington_storm_night", "darwin_thunderstorm_gusts"];
const HEAT = ["phoenix_heat_afternoon"];
const ALL = [...REQUIRED, ...WIND, ...HEAT];

interface Fixture {
  name: string;
  inputs: { lat: number; lon: number; time_utc: string; cloud_cover: number; precip_mm: number; snowfall_cm: number; wmo_code: number; wind_gust_kmh?: number; temp_c?: number };
  expected: {
    sun_altitude_deg: number;
    moon_altitude_deg: number;
    moon_phase: number;
    moon_x: number | null;
    overlays: string[];
    weather: string;
    light: string;
    sun_x: number | null;
    sunrise_utc: string | null;
    sunset_utc: string | null;
    gradient: string[];
  };
}
const load = (name: string): Fixture => JSON.parse(readFileSync(join(dir, `${name}.json`), "utf8"));

describe("sky fixtures", () => {
  it("contains the 12 required names (spec 8.4), the wind and storm cases and heat, nothing else", () => {
    const files = readdirSync(dir).filter((f) => f.endsWith(".json")).map((f) => f.replace(/\.json$/, "")).sort();
    expect(files).toEqual([...ALL].sort());
    expect(CASES.map((c) => c.name).sort()).toEqual([...ALL].sort());
  });

  it("every file validates against sky-fixture.v1", () => {
    const ajv = new Ajv2020({ allErrors: true });
    addFormats(ajv);
    const validate = ajv.compile(JSON.parse(readFileSync(join(root, "schemas", "sky-fixture.v1.schema.json"), "utf8")));
    for (const name of ALL) {
      expect(validate(load(name)), `${name}: ${JSON.stringify(validate.errors)}`).toBe(true);
    }
  });

  it("regeneration produces no diff", () => {
    for (const [file, body] of buildAll()) {
      expect(readFileSync(join(dir, file), "utf8"), file).toBe(body);
    }
  });

  describe("named conditions", () => {
    it("cebu_night_rain: deep night with rain", () => {
      const f = load("cebu_night_rain");
      expect(f.inputs.time_utc).toBe("2026-11-29T15:40:00Z");
      expect(f.expected.sun_altitude_deg).toBeLessThan(-18);
      expect(f.expected.overlays).toContain("rain");
      expect(f.expected.gradient[0]).not.toBe("");
    });
    it("krakow_dusk_snow: dusk band (-18..-6) with snow", () => {
      const f = load("krakow_dusk_snow");
      expect(f.inputs.time_utc).toBe("2026-11-29T15:40:00Z");
      expect(f.expected.sun_altitude_deg).toBeLessThan(-6);
      expect(f.expected.sun_altitude_deg).toBeGreaterThan(-18);
      expect(f.expected.overlays).toContain("snow");
      expect(f.expected.overlays).not.toContain("rain");
    });
    it("paramaribo_noon_clear: sun high, clear", () => {
      const f = load("paramaribo_noon_clear");
      expect(f.expected.sun_altitude_deg).toBeGreaterThan(75);
      expect(f.expected.overlays).toEqual(["sun"]);
    });
    it("vancouver_sunrise_fog: within 15 minutes of sunrise, wmo 45, fog", () => {
      const f = load("vancouver_sunrise_fog");
      expect(f.inputs.wmo_code).toBe(45);
      expect(f.expected.overlays).toContain("fog");
      const t = Date.parse(f.inputs.time_utc);
      const obs = new Astronomy.Observer(f.inputs.lat, f.inputs.lon, 0);
      const rise = Astronomy.SearchRiseSet(Astronomy.Body.Sun, obs, +1, new Date(t - 12 * 3_600_000), 1)!;
      expect(Math.abs(t - rise.date.getTime())).toBeLessThanOrEqual(15 * 60_000);
      expect(f.expected.sun_altitude_deg).toBeGreaterThan(-1);
      expect(f.expected.sun_altitude_deg).toBeLessThan(5);
    });
    it("tromso_polar_night: sun below the horizon all day, no sunrise or sunset", () => {
      const f = load("tromso_polar_night");
      expect(f.inputs.time_utc.slice(0, 7)).toBe("2026-12");
      expect(f.expected.sun_altitude_deg).toBeLessThan(0);
      expect(f.expected.sunrise_utc).toBeNull();
      expect(f.expected.sunset_utc).toBeNull();
      expect(f.expected.sun_x).toBeNull();
    });
    it("tromso_midnight_sun: sun above the horizon at local midnight, no sunrise or sunset", () => {
      const f = load("tromso_midnight_sun");
      expect(f.inputs.time_utc).toBe("2026-06-21T22:00:00Z"); // 00:00 CEST
      expect(f.expected.sun_altitude_deg).toBeGreaterThan(0);
      expect(f.expected.sunrise_utc).toBeNull();
      expect(f.expected.sunset_utc).toBeNull();
      expect(f.expected.overlays).toContain("sun");
      expect(f.expected.sun_x).not.toBeNull();
    });
    it("amsterdam_overcast_day: day sky, heavy cloud", () => {
      const f = load("amsterdam_overcast_day");
      expect(f.expected.sun_altitude_deg).toBeGreaterThan(20);
      expect(f.expected.overlays).toContain("clouds_heavy");
    });
    it("dubai_golden_hour: altitude between 0 and 10 degrees", () => {
      const f = load("dubai_golden_hour");
      expect(f.expected.sun_altitude_deg).toBeGreaterThan(0);
      expect(f.expected.sun_altitude_deg).toBeLessThan(10);
    });
    it("sydney_clear_night_full_moon: clear, night, real full moon night, moon up", () => {
      const f = load("sydney_clear_night_full_moon");
      expect(f.inputs.cloud_cover).toBeLessThan(40);
      expect(f.expected.sun_altitude_deg).toBeLessThan(-18);
      expect(f.expected.moon_altitude_deg).toBeGreaterThan(30);
      expect(Math.abs(f.expected.moon_phase - 0.5)).toBeLessThan(0.02);
      expect(f.expected.overlays).toEqual(["moon", "stars"]);
      // Independent oracle: a full moon within 12 hours of the fixture time.
      const t = Date.parse(f.inputs.time_utc);
      const full = Astronomy.SearchMoonPhase(180, new Date(t - 2 * 86_400_000), 4)!;
      expect(Math.abs(full.date.getTime() - t)).toBeLessThan(12 * 3_600_000);
    });
    it("reykjavik_civil_twilight: altitude between -6 and 0 degrees", () => {
      const f = load("reykjavik_civil_twilight");
      expect(f.expected.sun_altitude_deg).toBeGreaterThan(-6);
      expect(f.expected.sun_altitude_deg).toBeLessThan(0);
    });
    it("lagos_heavy_rain_day: daytime with heavy rain", () => {
      const f = load("lagos_heavy_rain_day");
      expect(f.expected.sun_altitude_deg).toBeGreaterThan(20);
      expect(f.inputs.precip_mm).toBeGreaterThanOrEqual(10);
      expect(f.expected.overlays).toEqual(["clouds_heavy", "rain"]); // decision 7: no sun under heavy cloud
    });
    it("amsterdam_windy_day: gusts 50-90 add wind, the sun stays", () => {
      const f = load("amsterdam_windy_day");
      expect(f.inputs.wind_gust_kmh).toBeGreaterThanOrEqual(50);
      expect(f.inputs.wind_gust_kmh).toBeLessThan(90);
      expect(f.expected.overlays).toEqual(["sun", "clouds_light", "wind"]);
    });
    it("wellington_storm_night: gusts >= 90 add storm and heavy cloud, no moon or stars", () => {
      const f = load("wellington_storm_night");
      expect(f.inputs.wind_gust_kmh).toBeGreaterThanOrEqual(90);
      expect(f.expected.sun_altitude_deg).toBeLessThan(-6);
      expect(f.expected.moon_altitude_deg).toBeGreaterThan(0); // the moon is up, but the storm hides it
      expect(f.expected.overlays).toEqual(["clouds_heavy", "rain", "storm"]);
      expect(f.expected.moon_x).toBeNull();
    });
    it("darwin_thunderstorm_gusts: storm gusts in a thunderstorm only add wind", () => {
      const f = load("darwin_thunderstorm_gusts");
      expect(f.inputs.wmo_code).toBeGreaterThanOrEqual(95);
      expect(f.inputs.wind_gust_kmh).toBeGreaterThanOrEqual(90);
      expect(f.expected.overlays).toEqual(["clouds_heavy", "rain", "wind"]);
      expect(f.expected.weather).toBe("thunder");
    });
    it("phoenix_heat_afternoon: 35 degrees or more under a clear sky is the heat sky", () => {
      const f = load("phoenix_heat_afternoon");
      expect(f.inputs.temp_c).toBeGreaterThanOrEqual(35);
      expect(f.expected.weather).toBe("heat");
      expect(f.expected.light).toBe("day");
    });
    it("quito_equator_noon: near the equator with the sun near the zenith", () => {
      const f = load("quito_equator_noon");
      expect(Math.abs(f.inputs.lat)).toBeLessThan(1);
      expect(f.expected.sun_altitude_deg).toBeGreaterThan(80);
    });
  });
});
