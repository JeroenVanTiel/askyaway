import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { gunzipSync } from "node:zlib";
import { afterAll, beforeAll, describe, expect, it, vi } from "vitest";
import { ADMIN1_ISO, isoSubdivision } from "../src/admin1-iso.ts";
import { buildDays, type DaysCity } from "../src/days.ts";
import { createBindings, type TestBindings } from "./helpers/bindings.ts";
import { fakeFetch, HAMBURG, json, MUNICH, recording } from "./helpers/recordings.ts";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const NOW = Date.parse("2026-12-06T10:00:00Z");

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

/** Serves the recorded Nager.Date responses for DE; a fresh KV prefix per test via a new namespace key space. */
const nagerRecorded = () =>
  fakeFetch((url) => {
    const m = /\/PublicHolidays\/(\d{4})\/DE$/.exec(url.pathname);
    if (!m) return json([], 204);
    return json(recording(`nager-de-${m[1]}.json`));
  });

async function clearKv() {
  const { keys } = await b.env.REGISTRY.list({ prefix: "hol:" });
  await Promise.all(keys.map((k) => b.env.REGISTRY.delete(k.name)));
}

const city = (c: typeof MUNICH): DaysCity => ({ country: c.country, admin1: c.admin1, tz: c.tz });
const dates = (days: Array<{ date: string }>) => days.map((d) => d.date);

describe("subdivision holidays (REQ-DAY-004)", () => {
  it("includes the DE-BY holiday for Munich but not for Hamburg", async () => {
    await clearKv();
    const { fetcher } = nagerRecorded();
    const munich = await buildDays({ fetcher, kv: b.env.REGISTRY }, city(MUNICH), NOW);
    const hamburg = await buildDays({ fetcher, kv: b.env.REGISTRY }, city(HAMBURG), NOW);

    const epiphany = (days: typeof munich) => days.find((d) => d.date === "2027-01-06");
    expect(epiphany(munich)).toMatchObject({ kind: "public_holiday", name_key: "day.epiphany", name_en: "Epiphany" });
    expect(epiphany(munich)?.name_local).toBe("Heilige Drei Könige");
    expect(epiphany(hamburg)).toBeUndefined();
  });

  it("includes national holidays for both", async () => {
    await clearKv();
    const { fetcher } = nagerRecorded();
    for (const c of [MUNICH, HAMBURG]) {
      const days = await buildDays({ fetcher, kv: b.env.REGISTRY }, city(c), NOW);
      expect(days.filter((d) => d.kind === "public_holiday").map((d) => d.name_key)).toEqual(
        expect.arrayContaining(["day.christmas_day", "day.new_years_day"]),
      );
    }
  });

  it("excludes a regional holiday when the city's country has no admin1 mapping", async () => {
    await clearKv();
    const { fetcher } = fakeFetch(() =>
      json([
        { date: "2026-12-10", localName: "Landelijk", name: "National Day", countryCode: "XX", counties: null, types: ["Public"] },
        { date: "2026-12-11", localName: "Regionaal", name: "Regional Day", countryCode: "XX", counties: ["XX-01"], types: ["Public"] },
      ]),
    );
    const days = await buildDays({ fetcher, kv: b.env.REGISTRY }, { country: "XX", admin1: "Somewhere", tz: "UTC" }, NOW);
    expect(dates(days)).toEqual(["2026-12-10"]);
  });

  it("keeps only holidays whose types include Public", async () => {
    await clearKv();
    const { fetcher } = fakeFetch(() =>
      json([
        { date: "2026-12-10", localName: "A", name: "Public One", counties: null, types: ["Public"] },
        { date: "2026-12-11", localName: "B", name: "Bank Only", counties: null, types: ["Bank"] },
        { date: "2026-12-12", localName: "C", name: "Optional Only", counties: null, types: ["Optional"] },
      ]),
    );
    const days = await buildDays({ fetcher, kv: b.env.REGISTRY }, { country: "XX", tz: "UTC" }, NOW);
    expect(dates(days)).toEqual(["2026-12-10"]);
  });
});

describe("important days", () => {
  const SPRING = Date.parse("2027-04-20T10:00:00Z");
  const nl = { country: "NL", admin1: "Utrecht", tz: "Europe/Amsterdam" };

  it("merges the S04 evaluator output with public holidays, sorted by date", async () => {
    await clearKv();
    const { fetcher } = fakeFetch(() =>
      json([
        { date: "2027-05-17", localName: "Tweede Pinksterdag", name: "Whit Monday", counties: null, types: ["Public"] },
        { date: "2027-04-27", localName: "Koningsdag", name: "King's Day", counties: null, types: ["Public"] },
        { date: "2027-05-06", localName: "Hemelvaartsdag", name: "Ascension Day", counties: null, types: ["Public"] },
      ]),
    );
    const days = await buildDays({ fetcher, kv: b.env.REGISTRY }, nl, SPRING);
    expect(days.map((d) => `${d.date} ${d.kind} ${d.name_key}`)).toEqual([
      "2027-04-27 public_holiday day.kings_day",
      "2027-05-06 public_holiday day.ascension_day",
      "2027-05-09 important_day day.mothers_day",
      "2027-05-17 public_holiday day.whit_monday",
    ]);
    expect(dates(days)).toEqual([...dates(days)].sort());
  });

  it("lists a public holiday once when an important day has the same date and key", async () => {
    await clearKv();
    const { fetcher } = fakeFetch(() =>
      json([{ date: "2027-05-09", localName: "Moederdag", name: "Mother's Day", counties: null, types: ["Public"] }]),
    );
    const days = await buildDays({ fetcher, kv: b.env.REGISTRY }, nl, SPRING);
    expect(days.filter((d) => d.date === "2027-05-09")).toEqual([
      { date: "2027-05-09", kind: "public_holiday", name_key: "day.mothers_day", name_local: "Moederdag", name_en: "Mother's Day" },
    ]);
  });

  it("still returns important days when Nager.Date is down", async () => {
    await clearKv();
    const { fetcher } = fakeFetch(() => json({}, 503));
    const days = await buildDays({ fetcher, kv: b.env.REGISTRY }, nl, SPRING);
    expect(days.map((d) => d.name_key)).toEqual(["day.mothers_day"]);
    // A failed fetch is not cached.
    expect(await b.env.REGISTRY.get("hol:NL:2027")).toBeNull();
  });
});

describe("window", () => {
  const holidays = [-1, 0, 1, 59, 60].map((offset) => {
    const d = new Date(Date.UTC(2026, 11, 6 + offset)).toISOString().slice(0, 10);
    return { date: d, localName: `L${offset}`, name: `Day ${offset}`, counties: null, types: ["Public"] };
  });

  it("covers 60 days from the city's local today", async () => {
    await clearKv();
    const { fetcher } = fakeFetch(() => json(holidays));
    const days = await buildDays({ fetcher, kv: b.env.REGISTRY }, { country: "XX", tz: "Europe/Berlin" }, NOW);
    expect(dates(days)).toEqual(["2026-12-06", "2026-12-07", "2027-02-03"]);
  });

  it("starts at the local date, not the UTC date", async () => {
    await clearKv();
    const { fetcher } = fakeFetch(() => json(holidays));
    // 2026-12-06 23:30 UTC is already 2026-12-07 in Manila (UTC+8).
    const late = Date.parse("2026-12-06T23:30:00Z");
    const days = await buildDays({ fetcher, kv: b.env.REGISTRY }, { country: "XX", tz: "Asia/Manila" }, late);
    expect(dates(days)[0]).toBe("2026-12-07");
    expect(dates(days)).not.toContain("2026-12-06");
  });
});

describe("holiday cache", () => {
  it("fetches each country-year once and then serves from KV", async () => {
    await clearKv();
    const first = nagerRecorded();
    await buildDays({ fetcher: first.fetcher, kv: b.env.REGISTRY }, city(MUNICH), NOW);
    expect(first.calls.map((c) => c.url.pathname)).toEqual(["/api/v3/PublicHolidays/2026/DE", "/api/v3/PublicHolidays/2027/DE"]);
    expect(await b.env.REGISTRY.get("hol:DE:2026")).not.toBeNull();
    expect(await b.env.REGISTRY.get("hol:DE:2027")).not.toBeNull();

    const second = nagerRecorded();
    await buildDays({ fetcher: second.fetcher, kv: b.env.REGISTRY }, city(HAMBURG), NOW);
    expect(second.calls).toHaveLength(0);
  });

  it("only fetches one year when the window stays inside it", async () => {
    await clearKv();
    const { fetcher, calls } = nagerRecorded();
    await buildDays({ fetcher, kv: b.env.REGISTRY }, city(MUNICH), Date.parse("2026-09-01T10:00:00Z"));
    expect(calls.map((c) => c.url.pathname)).toEqual(["/api/v3/PublicHolidays/2026/DE"]);
  });
});

describe("admin1 to ISO 3166-2", () => {
  it("maps GeoNames admin1 names", () => {
    expect(isoSubdivision("DE", "Bavaria")).toBe("DE-BY");
    expect(isoSubdivision("DE", "Hamburg")).toBe("DE-HH");
    expect(isoSubdivision("DE", "State of Berlin")).toBe("DE-BE");
    expect(isoSubdivision("US", "California")).toBe("US-CA");
    expect(isoSubdivision("GB", "Scotland")).toBe("GB-SCT");
    expect(isoSubdivision("ES", "Catalonia")).toBe("ES-CT");
    expect(isoSubdivision("CH", "Zurich")).toBe("CH-ZH");
  });

  it("returns null for unknown names, missing admin1 and unmapped countries", () => {
    expect(isoSubdivision("DE", "Atlantis")).toBeNull();
    expect(isoSubdivision("DE", undefined)).toBeNull();
    expect(isoSubdivision("NL", "Utrecht")).toBeNull();
  });

  it("is consistent with the shipped city index", () => {
    const index = JSON.parse(gunzipSync(readFileSync(join(root, "data", "city-index.v1.json.gz"))).toString("utf8")) as {
      admin1: string[];
      cities: Array<[number, string, string, string, number | null]>;
    };
    const names = new Map<string, Set<string>>();
    for (const row of index.cities) {
      if (row[4] === null) continue;
      const set = names.get(row[3]) ?? new Set<string>();
      set.add(index.admin1[row[4]]!);
      names.set(row[3], set);
    }
    for (const [country, table] of Object.entries(ADMIN1_ISO)) {
      const inIndex = names.get(country) ?? new Set<string>();
      expect([...inIndex].filter((n) => !(n in table)), `${country} admin1 names without a code`).toEqual([]);
      expect(Object.keys(table).filter((n) => !inIndex.has(n)), `${country} table names not in the index`).toEqual([]);
      for (const code of Object.values(table)) expect(code).toMatch(new RegExp(`^${country}-[A-Z0-9]{1,3}$`));
      expect(new Set(Object.values(table)).size, `${country} codes are unique`).toBe(Object.keys(table).length);
    }
  });
});
