import { readdirSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import type { PlaceDay } from "../../src/days.ts";
import { haversineKm } from "../../src/geo.ts";
import {
  dedupeMoments,
  evaluateRules,
  momentId,
  type DailyForecast,
  type HazardAlert,
  type MomentContext,
  type QuakeEvent,
} from "../../src/moments/index.ts";

const fixtureDir = join(dirname(fileURLToPath(import.meta.url)), "fixtures");
const MS_DAY = 86_400_000;
const NOW = Date.parse("2026-07-10T12:00:00Z");
const CITY = { id: "2867714", lat: 48.1374, lon: 11.5755, tz: "UTC" };
const KM_PER_DEG_LAT = (6371 * Math.PI) / 180;

interface FixtureCase {
  name: string;
  ctx: {
    snowfallLast3hCm?: number;
    noSnowInLast120d?: boolean;
    tmax?: number[];
    tmin?: number[];
    maxGustNext24hKmh?: number;
    days?: PlaceDay[];
    hazards?: HazardAlert[];
    quakes?: Array<{ id: string; mag: number; km: number; agoMin: number }>;
    city?: MomentContext["city"];
  };
  expect: boolean;
}
interface Fixture {
  type: string;
  severity: string;
  cases: FixtureCase[];
}

/** Daily forecast whose day 0 is the UTC day containing NOW (the fixture city is in UTC). */
function dailyFrom(tmax?: number[], tmin?: number[]): DailyForecast[] {
  const n = Math.max(tmax?.length ?? 0, tmin?.length ?? 0) || 6;
  const day0 = Math.floor(NOW / MS_DAY) * MS_DAY;
  return Array.from({ length: n }, (_, i) => ({
    date: new Date(day0 + i * MS_DAY).toISOString().slice(0, 10),
    startMs: day0 + i * MS_DAY,
    endMs: day0 + (i + 1) * MS_DAY,
    tmax: tmax?.[i] ?? 20,
    tmin: tmin?.[i] ?? 5,
  }));
}

function contextFor(c: FixtureCase["ctx"]): MomentContext {
  const city = c.city ?? CITY;
  const quakes: QuakeEvent[] = (c.quakes ?? []).map((q) => ({
    id: q.id,
    mag: q.mag,
    lat: city.lat + q.km / KM_PER_DEG_LAT,
    lon: city.lon,
    timeMs: NOW - q.agoMin * 60_000,
  }));
  return {
    city,
    nowMs: NOW,
    snowfallLast3hCm: c.snowfallLast3hCm ?? 0,
    noSnowInLast120d: c.noSnowInLast120d ?? true,
    daily: dailyFrom(c.tmax, c.tmin),
    maxGustNext24hKmh: c.maxGustNext24hKmh ?? 20,
    days: c.days ?? [],
    hazards: c.hazards ?? [],
    quakes,
  };
}

const fixtures: Fixture[] = readdirSync(fixtureDir)
  .filter((f) => f.endsWith(".json"))
  .sort()
  .map((f) => JSON.parse(readFileSync(join(fixtureDir, f), "utf8")) as Fixture);

describe("moment rules (fixtures)", () => {
  it("covers all 7 rules with at least one trigger and one non-trigger each", () => {
    expect(fixtures.map((f) => f.type).sort()).toEqual(
      ["cold_snap", "earthquake", "first_snow", "hazard_alert", "heat_wave", "holiday_tomorrow", "storm"],
    );
    for (const f of fixtures) {
      expect(f.cases.some((c) => c.expect), `${f.type} trigger`).toBe(true);
      expect(f.cases.some((c) => !c.expect), `${f.type} non-trigger`).toBe(true);
      expect(f.cases.length, f.type).toBeGreaterThanOrEqual(2);
    }
  });

  for (const f of fixtures) {
    describe(f.type, () => {
      for (const c of f.cases) {
        it(`${c.expect ? "triggers" : "does not trigger"}: ${c.name}`, () => {
          const out = evaluateRules(contextFor(c.ctx));
          const mine = out.filter((m) => m.type === f.type);
          if (c.expect) {
            expect(mine.length).toBeGreaterThanOrEqual(1);
            expect(mine[0]!.severity).toBe(f.severity);
          } else {
            expect(mine).toEqual([]);
          }
          // Cases are isolated: no other rule fires on these fixtures.
          expect(out.filter((m) => m.type !== f.type)).toEqual([]);
        });
      }
    });
  }
});

describe("earthquake distance", () => {
  it("measures the fixture offsets with the same haversine the rule uses", () => {
    const q = contextFor({ quakes: [{ id: "x", mag: 5, km: 150, agoMin: 1 }] }).quakes[0]!;
    expect(haversineKm(CITY.lat, CITY.lon, q.lat, q.lon)).toBeCloseTo(150, 1);
  });

  it("emits one moment per qualifying event, with the event time as `at`", () => {
    const ctx = contextFor({
      quakes: [
        { id: "a", mag: 5.2, km: 100, agoMin: 20 },
        { id: "b", mag: 4.5, km: 30, agoMin: 5 },
      ],
    });
    const out = evaluateRules(ctx).filter((m) => m.type === "earthquake");
    expect(out).toHaveLength(2);
    expect(out.map((m) => m.at).sort()).toEqual([new Date(NOW - 20 * 60_000).toISOString().replace(/\.\d{3}Z$/, "Z"), new Date(NOW - 5 * 60_000).toISOString().replace(/\.\d{3}Z$/, "Z")].sort());
    expect(new Set(out.map((m) => m.id)).size).toBe(2);
  });
});

describe("moment ids", () => {
  it("are deterministic: same city, type and date give the same id", () => {
    const ctx = contextFor({ tmax: [36, 36, 36, 20, 20] });
    const a = evaluateRules(ctx)[0]!;
    const b = evaluateRules({ ...ctx })[0]!;
    expect(a.id).toBe(b.id);
    expect(a.id).toBe(momentId(CITY.id, "heat_wave", "2026-07-10"));
  });

  it("differ between cities, types and dates", () => {
    expect(momentId("1", "storm", "2026-07-10")).not.toBe(momentId("2", "storm", "2026-07-10"));
    expect(momentId("1", "storm", "2026-07-10")).not.toBe(momentId("1", "heat_wave", "2026-07-10"));
    expect(momentId("1", "storm", "2026-07-10")).not.toBe(momentId("1", "storm", "2026-07-11"));
  });

  it("use the local date of the city", () => {
    const ctx = contextFor({ city: { id: "2193733", lat: -36.85, lon: 174.76, tz: "Pacific/Auckland" }, maxGustNext24hKmh: 100 });
    expect(evaluateRules(ctx)[0]!.id).toBe("2193733-storm-2026-07-11");
  });

  it("fit push-payload.v1 (1 to 64 characters), also for earthquakes with long event ids", () => {
    const ctx = contextFor({ quakes: [{ id: "us7000abcdefghijklmnopqrstuvwxyz0123456789", mag: 6, km: 10, agoMin: 1 }] });
    const id = evaluateRules(ctx)[0]!.id;
    expect(id.length).toBeGreaterThan(0);
    expect(id.length).toBeLessThanOrEqual(64);
  });
});

describe("7-day dedupe", () => {
  const stormAt = (daysAgo: number) => ({
    id: `x-${daysAgo}`,
    type: "storm" as const,
    severity: "normal" as const,
    at: new Date(NOW - daysAgo * MS_DAY).toISOString(),
  });
  const candidate = () => evaluateRules(contextFor({ maxGustNext24hKmh: 100 }));

  it("drops a moment of the same type seen within the last 7 days", () => {
    expect(dedupeMoments(candidate(), [stormAt(3)], NOW)).toEqual([]);
    expect(dedupeMoments(candidate(), [stormAt(6.9)], NOW)).toEqual([]);
  });

  it("lets it through again after 7 days", () => {
    expect(dedupeMoments(candidate(), [stormAt(7.1)], NOW)).toHaveLength(1);
  });

  it("only dedupes the same type", () => {
    expect(dedupeMoments(candidate(), [{ ...stormAt(1), type: "heat_wave" as const }], NOW)).toHaveLength(1);
  });

  it("drops an exact id repeat (retries do not duplicate), even when old", () => {
    const c = candidate();
    expect(dedupeMoments(c, [{ ...stormAt(30), id: c[0]!.id }], NOW)).toEqual([]);
  });

  it("exempts earthquakes: a second event within 7 days is a new moment", () => {
    const quakes = (id: string) => evaluateRules(contextFor({ quakes: [{ id, mag: 5.5, km: 20, agoMin: 5 }] }));
    const first = quakes("us1");
    const second = quakes("us2");
    expect(dedupeMoments(second, first, NOW)).toHaveLength(1);
    // The same event again is the same moment (id), so it is still dropped.
    expect(dedupeMoments(first, first, NOW)).toEqual([]);
  });

  it("keeps one candidate per non-earthquake type", () => {
    const c = candidate();
    expect(dedupeMoments([...c, ...c], [], NOW)).toHaveLength(1);
  });
});
