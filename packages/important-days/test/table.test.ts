import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { daysInRange, type ImportantDaysTable } from "../src/index.ts";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..", "..", "..");
const table = JSON.parse(
  readFileSync(resolve(root, "data", "important-days.v1.json"), "utf8"),
) as ImportantDaysTable;

const COUNTRIES = [
  "NL", "BE", "DE", "GB", "IE", "FR", "PL", "US", "CA", "AU",
  "MX", "PH", "IN", "TR", "MA", "SR", "ID", "BR", "EG", "JO",
];

// Expected 2027 dates, hand-derived from the rule descriptions in the sources:
//  - 1 May 2027 is a Saturday, so the 2nd Sunday of May is 9 May and the last Sunday is 30 May.
//  - 1 Jun 2027 is a Tuesday: 2nd Sunday of June is 13 Jun, 3rd Sunday is 20 Jun.
//  - 1 Aug 2027 is a Sunday: 2nd Sunday of August is 8 Aug. 1 Sep 2027 is a Wednesday: 5 Sep.
//  - Easter 2027 is 28 Mar; Mothering Sunday = -21 = 7 Mar; Ascension = +39 = 6 May.
const MOTHERS_2027: Record<string, string> = {
  NL: "2027-05-09", BE: "2027-05-09", DE: "2027-05-09", GB: "2027-03-07", IE: "2027-03-07",
  FR: "2027-05-30", PL: "2027-05-26", US: "2027-05-09", CA: "2027-05-09", AU: "2027-05-09",
  MX: "2027-05-10", PH: "2027-05-09", IN: "2027-05-09", TR: "2027-05-09", MA: "2027-05-30",
  SR: "2027-05-09", ID: "2027-12-22", BR: "2027-05-09", EG: "2027-03-21", JO: "2027-03-21",
};
const FATHERS_2027: Record<string, string> = {
  NL: "2027-06-20", BE: "2027-06-13", DE: "2027-05-06", GB: "2027-06-20", IE: "2027-06-20",
  FR: "2027-06-20", PL: "2027-06-23", US: "2027-06-20", CA: "2027-06-20", AU: "2027-09-05",
  MX: "2027-06-20", PH: "2027-06-20", IN: "2027-06-20", TR: "2027-06-20", MA: "2027-06-20",
  SR: "2027-06-20", ID: "2027-11-12", BR: "2027-08-08", EG: "2027-06-21", JO: "2027-06-21",
};

describe("data/important-days.v1.json", () => {
  it("has v=1 and every rule has a key, countries, rule and https source_url", () => {
    expect(table.v).toBe(1);
    for (const r of table.rules) {
      expect(r.key).toMatch(/^[a-z_]+$/);
      expect(r.countries.length).toBeGreaterThan(0);
      expect(r.source_url).toMatch(/^https:\/\//);
    }
  });

  it("covers the 20 M0 countries and no others", () => {
    const covered = new Set(table.rules.flatMap((r) => r.countries));
    expect([...covered].sort()).toEqual([...COUNTRIES].sort());
  });

  it("lists each country at most once per key", () => {
    const seen = new Set<string>();
    for (const r of table.rules) {
      for (const c of r.countries) {
        const id = `${r.key}:${c}`;
        expect(seen.has(id), id).toBe(false);
        seen.add(id);
      }
    }
  });

  it.each(COUNTRIES)("%s has Mother's Day and Father's Day in 2027 on the expected dates", (c) => {
    const days = daysInRange(table, c, "2027-01-01", "2027-12-31");
    expect(days).toEqual(
      [
        { date: MOTHERS_2027[c]!, kind: "important_day", name_key: "day.mothers_day" },
        { date: FATHERS_2027[c]!, kind: "important_day", name_key: "day.fathers_day" },
      ].sort((a, b) => a.date.localeCompare(b.date)),
    );
  });

  it.each(["en", "nl"])("every table key has a non-empty day.<key> string in %s", (locale) => {
    const strings = JSON.parse(
      readFileSync(resolve(root, "docs", "strings", `${locale}.json`), "utf8"),
    ) as Record<string, string>;
    for (const key of new Set(table.rules.map((r) => r.key))) {
      expect(strings[`day.${key}`], `day.${key}`).toBeTruthy();
    }
  });

  it("evaluates to exactly one Mother's Day and one Father's Day per country in 2026-2030", () => {
    for (let y = 2026; y <= 2030; y++) {
      for (const c of COUNTRIES) {
        const names = daysInRange(table, c, `${y}-01-01`, `${y}-12-31`).map((d) => d.name_key);
        expect(names.sort(), `${c} ${y}`).toEqual(["day.fathers_day", "day.mothers_day"]);
      }
    }
  });
});
