// Moon altitude and phase tests.
//
// Independent oracle: `astronomy-engine` (MIT, devDependency only; full ephemeris, not Meeus).
// src/moon.ts implements the truncated Meeus chapter 47 series (decision 5 in docs/sky-model.md),
// so its accuracy is limited; the tolerances below state what that truncation achieves.
import * as Astronomy from "astronomy-engine";
import { describe, expect, it } from "vitest";
import { moonLongitude, moonPhase, moonPosition } from "../src/moon.ts";

const SYDNEY = { lat: -33.8688, lon: 151.2093 };
const HOUR_MS = 3_600_000;

/** All instants of a given lunar phase (0 new, 90, 180 full, 270) between two dates. */
function phaseInstants(phaseDeg: number, from: string, to: string): Date[] {
  const out: Date[] = [];
  let t = new Date(from);
  const end = new Date(to).getTime();
  for (;;) {
    const e = Astronomy.SearchMoonPhase(phaseDeg, t, 40);
    if (!e || e.date.getTime() > end) break;
    out.push(e.date);
    t = new Date(e.date.getTime() + 5 * 86_400_000);
  }
  return out;
}

function circularDistance(a: number, b: number): number {
  const d = Math.abs(a - b) % 1;
  return Math.min(d, 1 - d);
}

/** Geocentric (no parallax, no refraction) altitude of the Moon from the oracle. */
function oracleMoonAltitude(lat: number, lon: number, date: Date): number {
  const eqj = Astronomy.GeoVector(Astronomy.Body.Moon, date, false);
  const rot = Astronomy.Rotation_EQJ_EQD(date);
  const eqd = Astronomy.EquatorFromVector(Astronomy.RotateVector(rot, eqj));
  const obs = new Astronomy.Observer(lat, lon, 0);
  return Astronomy.Horizon(date, obs, eqd.ra, eqd.dec).altitude;
}

describe("moonPhase", () => {
  const fullMoons = phaseInstants(180, "2026-01-01T00:00:00Z", "2027-12-31T00:00:00Z");

  it("finds the 2026-2027 full moons in the oracle", () => {
    expect(fullMoons.length).toBeGreaterThanOrEqual(24);
  });

  for (let i = 0; i < 26; i++) {
    it(`full moon #${i + 1} gives phase 0.5 +- 0.02`, () => {
      const full = fullMoons[i];
      if (!full) return;
      expect(Math.abs(moonPhase(full.getTime()) - 0.5)).toBeLessThanOrEqual(0.02);
    });
  }

  it("new moons give phase 0 (or 1) +- 0.02", () => {
    for (const d of phaseInstants(0, "2026-01-01T00:00:00Z", "2027-12-31T00:00:00Z")) {
      expect(circularDistance(moonPhase(d.getTime()), 0)).toBeLessThanOrEqual(0.02);
    }
  });

  it("quarters give 0.25 and 0.75 +- 0.02", () => {
    for (const d of phaseInstants(90, "2026-01-01T00:00:00Z", "2027-06-30T00:00:00Z")) {
      expect(Math.abs(moonPhase(d.getTime()) - 0.25)).toBeLessThanOrEqual(0.02);
    }
    for (const d of phaseInstants(270, "2026-01-01T00:00:00Z", "2027-06-30T00:00:00Z")) {
      expect(Math.abs(moonPhase(d.getTime()) - 0.75)).toBeLessThanOrEqual(0.02);
    }
  });

  it("tracks the oracle phase angle within 0.005 over two years", () => {
    for (let t = Date.parse("2026-01-01T00:00:00Z"); t < Date.parse("2027-12-31T00:00:00Z"); t += 37 * HOUR_MS) {
      const want = Astronomy.MoonPhase(new Date(t)) / 360;
      expect(circularDistance(moonPhase(t), want)).toBeLessThanOrEqual(0.005);
    }
  });

  it("stays in [0, 1)", () => {
    for (let t = Date.parse("2026-01-01T00:00:00Z"); t < Date.parse("2026-03-01T00:00:00Z"); t += 5 * HOUR_MS) {
      const p = moonPhase(t);
      expect(p).toBeGreaterThanOrEqual(0);
      expect(p).toBeLessThan(1);
    }
  });
});

describe("moonLongitude", () => {
  it("is within 0.05 degrees of the oracle geocentric ecliptic longitude", () => {
    for (let t = Date.parse("2026-01-01T00:00:00Z"); t < Date.parse("2027-12-31T00:00:00Z"); t += 53 * HOUR_MS) {
      const want = Astronomy.EclipticGeoMoon(new Date(t)).lon;
      const d = Math.abs(((moonLongitude(t) - want + 540) % 360) - 180);
      expect(d).toBeLessThan(0.05);
    }
  });
});

describe("moonPosition altitude", () => {
  it("is within 0.05 degrees of the oracle geocentric altitude", () => {
    let worst = 0;
    for (const [lat, lon] of [
      [SYDNEY.lat, SYDNEY.lon],
      [50.0647, 19.945],
      [-0.1807, -78.4678],
      [64.1466, -21.9426],
    ] as const) {
      for (let t = Date.parse("2026-03-01T00:00:00Z"); t < Date.parse("2027-02-01T00:00:00Z"); t += 29 * HOUR_MS + 600_000) {
        const want = oracleMoonAltitude(lat, lon, new Date(t));
        const got = moonPosition(lat, lon, t).altitude;
        worst = Math.max(worst, Math.abs(got - want));
      }
    }
    expect(worst).toBeLessThan(0.05);
  });

  it("matches published moonrise/moonset sign for Sydney on every 2026-2027 full-moon night", () => {
    const obs = new Astronomy.Observer(SYDNEY.lat, SYDNEY.lon, 0);
    const fullMoons = phaseInstants(180, "2026-01-01T00:00:00Z", "2027-12-31T00:00:00Z");
    expect(fullMoons.length).toBeGreaterThanOrEqual(24);
    let above = 0;
    let below = 0;
    for (const full of fullMoons) {
      // The 36 hours starting at the full-moon instant; samples every 30 minutes.
      const start = full.getTime();
      const rises: number[] = [];
      const sets: number[] = [];
      let from = new Date(start - 24 * HOUR_MS);
      for (;;) {
        const r = Astronomy.SearchRiseSet(Astronomy.Body.Moon, obs, +1, from, 2);
        if (!r || r.date.getTime() > start + 40 * HOUR_MS) break;
        rises.push(r.date.getTime());
        from = new Date(r.date.getTime() + 60_000);
      }
      from = new Date(start - 24 * HOUR_MS);
      for (;;) {
        const s = Astronomy.SearchRiseSet(Astronomy.Body.Moon, obs, -1, from, 2);
        if (!s || s.date.getTime() > start + 40 * HOUR_MS) break;
        sets.push(s.date.getTime());
        from = new Date(s.date.getTime() + 60_000);
      }
      const events = [...rises.map((t) => ({ t, up: true })), ...sets.map((t) => ({ t, up: false }))].sort((a, b) => a.t - b.t);
      for (let t = start; t < start + 36 * HOUR_MS; t += 30 * 60_000) {
        const prev = [...events].reverse().find((e) => e.t <= t);
        const next = events.find((e) => e.t > t);
        if (!prev || !next) continue;
        // Published rise/set are topocentric upper-limb times; the model is geocentric centre.
        // They differ by up to about 20 minutes, so samples nearer an event than that are skipped.
        if (t - prev.t < 20 * 60_000 || next.t - t < 20 * 60_000) continue;
        const alt = moonPosition(SYDNEY.lat, SYDNEY.lon, t).altitude;
        if (prev.up) {
          expect(alt, new Date(t).toISOString()).toBeGreaterThan(0);
          above++;
        } else {
          expect(alt, new Date(t).toISOString()).toBeLessThan(0);
          below++;
        }
      }
    }
    expect(above).toBeGreaterThan(100);
    expect(below).toBeGreaterThan(100);
  });
});
