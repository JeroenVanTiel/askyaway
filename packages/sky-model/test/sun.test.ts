// Solar position tests (REQ-DAY-001).
//
// Reference values: the NOAA web calculator cannot be used from this environment, so the
// independent oracle is the `astronomy-engine` npm package (MIT, devDependency only). It uses a
// different algorithm (VSOP87-class ephemeris) from the NOAA general solar position equations
// implemented in src/sun.ts, so agreement is a genuine cross-check. Tolerances: altitude and
// azimuth 0.05 degrees, sunrise/sunset 2 minutes.
import * as Astronomy from "astronomy-engine";
import { describe, expect, it } from "vitest";
import { sunApparentLongitude, sunEvents, sunPosition } from "../src/sun.ts";

const ANGLE_TOL = 0.05;
const MINUTE_MS = 60_000;

interface City {
  name: string;
  lat: number;
  lon: number;
}
const CEBU: City = { name: "Cebu", lat: 10.3157, lon: 123.8854 };
const KRAKOW: City = { name: "Krakow", lat: 50.0647, lon: 19.945 };
const QUITO: City = { name: "Quito", lat: -0.1807, lon: -78.4678 };
const REYKJAVIK: City = { name: "Reykjavik", lat: 64.1466, lon: -21.9426 };
const TROMSO: City = { name: "Tromso", lat: 69.6492, lon: 18.9553 };

/**
 * Oracle: horizontal coordinates of the Sun via astronomy-engine.
 *
 * astronomy-engine's "normal" refraction is only physically meaningful down to about -0.5
 * degrees: it still adds 0.6 degrees at -2 and 0.08 degrees at -78. NOAA's formula (decision 5) also extrapolates
 * below the horizon, but smoothly towards 0. So above -0.5 degrees the oracle is the refracted
 * altitude; below that it is the geometric altitude, and the NOAA refraction term, which is
 * <= 0.05 degrees once the Sun is below -7.5 degrees, must stay inside the tolerance.
 */
function oracleSun(c: City, date: Date) {
  const obs = new Astronomy.Observer(c.lat, c.lon, 0);
  const eq = Astronomy.Equator(Astronomy.Body.Sun, date, obs, true, true);
  const geometric = Astronomy.Horizon(date, obs, eq.ra, eq.dec);
  const refracted = Astronomy.Horizon(date, obs, eq.ra, eq.dec, "normal");
  return {
    geometricAltitude: geometric.altitude,
    altitude: geometric.altitude > -0.5 ? refracted.altitude : geometric.altitude,
    azimuth: refracted.azimuth,
  };
}

function angleDiff(a: number, b: number): number {
  return Math.abs(((a - b + 540) % 360) - 180);
}

describe("sunPosition vs astronomy-engine oracle", () => {
  const cases: Array<[City, string]> = [
    [CEBU, "2026-11-29T15:40:00Z"],
    [CEBU, "2026-11-29T04:00:00Z"],
    [CEBU, "2026-03-20T09:00:00Z"],
    [KRAKOW, "2026-11-29T15:40:00Z"],
    [KRAKOW, "2026-06-21T10:30:00Z"],
    [KRAKOW, "2026-12-21T11:00:00Z"],
    [QUITO, "2026-03-20T17:00:00Z"],
    [QUITO, "2026-09-23T14:30:00Z"],
    [QUITO, "2026-07-01T22:00:00Z"],
    [REYKJAVIK, "2026-06-21T13:30:00Z"],
    [REYKJAVIK, "2026-03-21T10:00:00Z"],
    [REYKJAVIK, "2026-10-10T15:00:00Z"],
    [TROMSO, "2026-06-21T22:00:00Z"],
  ];
  for (const [city, iso] of cases) {
    it(`${city.name} ${iso}`, () => {
      const got = sunPosition(city.lat, city.lon, Date.parse(iso));
      const want = oracleSun(city, new Date(iso));
      expect(Math.abs(got.altitude - want.altitude)).toBeLessThanOrEqual(ANGLE_TOL);
      expect(angleDiff(got.azimuth, want.azimuth)).toBeLessThanOrEqual(ANGLE_TOL);
    });
  }

  it("hourly sweep over a day for every city and four seasons, excluding -7.5..-0.5 degrees", () => {
    let compared = 0;
    let nearHorizon = 0;
    for (const city of [CEBU, KRAKOW, QUITO, REYKJAVIK, TROMSO]) {
      for (const day of ["2026-03-20", "2026-06-21", "2026-09-23", "2026-12-21"]) {
        for (let m = 0; m < 24 * 60; m += 20) {
          const date = new Date(Date.parse(`${day}T00:00:00Z`) + m * 60_000);
          const want = oracleSun(city, date);
          // NOAA refraction between -7.5 and -0.5 degrees is an extrapolation with no oracle.
          if (want.geometricAltitude < -0.5 && want.geometricAltitude > -7.5) continue;
          const got = sunPosition(city.lat, city.lon, date.getTime());
          expect(Math.abs(got.altitude - want.altitude), `${city.name} ${date.toISOString()}`).toBeLessThanOrEqual(ANGLE_TOL);
          if (want.geometricAltitude > -85 && want.geometricAltitude < 85) {
            expect(angleDiff(got.azimuth, want.azimuth), `${city.name} ${date.toISOString()}`).toBeLessThanOrEqual(ANGLE_TOL);
          }
          compared++;
          if (want.geometricAltitude > -0.5 && want.geometricAltitude < 6) nearHorizon++;
        }
      }
    }
    expect(compared).toBeGreaterThan(1000);
    expect(nearHorizon).toBeGreaterThan(40);
  });

  it("azimuth is in [0, 360)", () => {
    for (let h = 0; h < 24; h++) {
      const p = sunPosition(KRAKOW.lat, KRAKOW.lon, Date.parse("2026-11-29T00:00:00Z") + h * 3_600_000);
      expect(p.azimuth).toBeGreaterThanOrEqual(0);
      expect(p.azimuth).toBeLessThan(360);
    }
  });
});

describe("sunEvents vs astronomy-engine oracle", () => {
  /** Oracle sunrise and sunset in the local mean solar day containing `iso`. */
  function oracleEvents(c: City, iso: string) {
    const t = Date.parse(iso);
    const day = Math.floor(t / 86_400_000 + c.lon / 360);
    const start = new Date((day - c.lon / 360) * 86_400_000);
    const obs = new Astronomy.Observer(c.lat, c.lon, 0);
    const rise = Astronomy.SearchRiseSet(Astronomy.Body.Sun, obs, +1, start, 1.5);
    const set = Astronomy.SearchRiseSet(Astronomy.Body.Sun, obs, -1, start, 1.5);
    return { rise: rise!.date.getTime(), set: set!.date.getTime() };
  }

  const cases: Array<[City, string]> = [
    [CEBU, "2026-11-29T15:40:00Z"],
    [CEBU, "2026-06-21T04:00:00Z"],
    [KRAKOW, "2026-11-29T15:40:00Z"],
    [KRAKOW, "2026-06-21T10:00:00Z"],
    [KRAKOW, "2026-03-20T10:00:00Z"],
    [QUITO, "2026-03-20T17:00:00Z"],
    [QUITO, "2026-12-06T17:00:00Z"],
    [REYKJAVIK, "2026-03-21T12:00:00Z"],
    [REYKJAVIK, "2026-06-21T13:00:00Z"],
    [REYKJAVIK, "2026-12-21T13:00:00Z"],
    [TROMSO, "2026-03-20T10:00:00Z"],
  ];
  for (const [city, iso] of cases) {
    it(`${city.name} ${iso}`, () => {
      const got = sunEvents(city.lat, city.lon, Date.parse(iso));
      const want = oracleEvents(city, iso);
      expect(got.sunrise).not.toBeNull();
      expect(got.sunset).not.toBeNull();
      expect(Math.abs(got.sunrise! - want.rise)).toBeLessThanOrEqual(2 * MINUTE_MS);
      expect(Math.abs(got.sunset! - want.set)).toBeLessThanOrEqual(2 * MINUTE_MS);
      expect(got.polar).toBeNull();
    });
  }

  it("sunrise is before sunset", () => {
    const e = sunEvents(KRAKOW.lat, KRAKOW.lon, Date.parse("2026-11-29T15:40:00Z"));
    expect(e.sunrise!).toBeLessThan(e.sunset!);
  });
});

describe("polar day and night (Tromso)", () => {
  it("detects polar night in December", () => {
    const e = sunEvents(TROMSO.lat, TROMSO.lon, Date.parse("2026-12-21T12:00:00Z"));
    expect(e).toEqual({ sunrise: null, sunset: null, polar: "night" });
    expect(sunPosition(TROMSO.lat, TROMSO.lon, Date.parse("2026-12-21T12:00:00Z")).altitude).toBeLessThan(0);
  });
  it("detects midnight sun in June", () => {
    const e = sunEvents(TROMSO.lat, TROMSO.lon, Date.parse("2026-06-21T12:00:00Z"));
    expect(e).toEqual({ sunrise: null, sunset: null, polar: "day" });
    // Local midnight (UTC+2 in summer; solar midnight is about 22:44 UTC): the sun stays up.
    expect(sunPosition(TROMSO.lat, TROMSO.lon, Date.parse("2026-06-21T22:00:00Z")).altitude).toBeGreaterThan(0);
  });
  it("southern polar mirror: Antarctic latitude in June is polar night", () => {
    expect(sunEvents(-75, 0, Date.parse("2026-06-21T12:00:00Z")).polar).toBe("night");
    expect(sunEvents(-75, 0, Date.parse("2026-12-21T12:00:00Z")).polar).toBe("day");
  });
});

describe("sunApparentLongitude vs astronomy-engine oracle", () => {
  it("matches the oracle ecliptic longitude within 0.02 degrees", () => {
    for (const iso of ["2026-03-20T12:00:00Z", "2026-07-04T00:00:00Z", "2026-11-29T15:40:00Z", "2027-01-15T06:00:00Z"]) {
      const want = Astronomy.SunPosition(new Date(iso)).elon;
      expect(angleDiff(sunApparentLongitude(Date.parse(iso)), want)).toBeLessThan(0.02);
    }
  });
});
