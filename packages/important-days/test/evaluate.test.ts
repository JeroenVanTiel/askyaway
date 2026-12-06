import { describe, expect, it } from "vitest";
import { daysInRange, easterDate, type ImportantDaysTable } from "../src/index.ts";

// Expected dates below are NOT computed by the evaluator. They come from published calendars
// (Easter dates, Mother's Day 2027 values from the task acceptance list) or are hand-derived
// from the weekday of the 1st of the month, shown in the comments.

describe("easterDate", () => {
  // Published Easter Sundays (Gregorian and Orthodox calendars), 2026-2030.
  const western: Record<number, string> = {
    2026: "2026-04-05",
    2027: "2027-03-28",
    2028: "2028-04-16",
    2029: "2029-04-01",
    2030: "2030-04-21",
  };
  const orthodox: Record<number, string> = {
    2026: "2026-04-12",
    2027: "2027-05-02",
    2028: "2028-04-16",
    2029: "2029-04-08",
    2030: "2030-04-28",
  };
  it.each(Object.entries(western))("western Easter %s", (y, d) => {
    expect(easterDate(Number(y), "western")).toBe(d);
  });
  it.each(Object.entries(orthodox))("orthodox Easter %s", (y, d) => {
    expect(easterDate(Number(y), "orthodox")).toBe(d);
  });
});

/** Evaluate one rule for a whole year and return the single date it produces. */
function only(rule: object, year: number, country = "XX", key = "test_day"): string[] {
  const table = { v: 1, rules: [{ key, countries: [country], rule }] } as ImportantDaysTable;
  return daysInRange(table, country, `${year}-01-01`, `${year}-12-31`).map((d) => d.date);
}

const years = [2026, 2027, 2028, 2029, 2030];
const each = (expected: string[]) => years.map((y, i) => [y, expected[i]] as const);

describe("fixed rule", () => {
  it.each(each(["2026-05-10", "2027-05-10", "2028-05-10", "2029-05-10", "2030-05-10"]))(
    "05-10 in %s",
    (y, d) => expect(only({ fixed: "05-10" }, y)).toEqual([d]),
  );
});

describe("nth weekday rule (ISO weekday, 7 = Sunday)", () => {
  // 2nd Sunday of May. 1 May: 2026 Fri, 2027 Sat, 2028 Mon, 2029 Tue, 2030 Wed.
  it.each(each(["2026-05-10", "2027-05-09", "2028-05-14", "2029-05-13", "2030-05-12"]))(
    "2nd Sunday of May %s",
    (y, d) => expect(only({ month: 5, weekday: 7, nth: 2 }, y)).toEqual([d]),
  );
  // 3rd Sunday of June. 1 June: 2026 Mon, 2027 Tue, 2028 Thu, 2029 Fri, 2030 Sat.
  it.each(each(["2026-06-21", "2027-06-20", "2028-06-18", "2029-06-17", "2030-06-16"]))(
    "3rd Sunday of June %s",
    (y, d) => expect(only({ month: 6, weekday: 7, nth: 3 }, y)).toEqual([d]),
  );
  // 1st Sunday of September. 1 Sep: 2026 Tue, 2027 Wed, 2028 Fri, 2029 Sat, 2030 Sun.
  it.each(each(["2026-09-06", "2027-09-05", "2028-09-03", "2029-09-02", "2030-09-01"]))(
    "1st Sunday of September %s",
    (y, d) => expect(only({ month: 9, weekday: 7, nth: 1 }, y)).toEqual([d]),
  );
  it("weekday 1 is Monday (1st Monday of September 2026 is the 7th)", () => {
    expect(only({ month: 9, weekday: 1, nth: 1 }, 2026)).toEqual(["2026-09-07"]);
  });
  it("returns nothing when the nth weekday does not exist (5th Sunday of February 2027)", () => {
    expect(only({ month: 2, weekday: 7, nth: 5 }, 2027)).toEqual([]);
  });
});

describe("last weekday rule (nth = -1)", () => {
  // Last Sunday of March (EU clock change): 29 Mar 2026, 28 Mar 2027, 26 Mar 2028, 25 Mar 2029,
  // 31 Mar 2030.
  it.each(each(["2026-03-29", "2027-03-28", "2028-03-26", "2029-03-25", "2030-03-31"]))(
    "last Sunday of March %s",
    (y, d) => expect(only({ month: 3, weekday: 7, nth: -1 }, y)).toEqual([d]),
  );
  // Last Monday of May (US Memorial Day).
  it.each(each(["2026-05-25", "2027-05-31", "2028-05-29", "2029-05-28", "2030-05-27"]))(
    "last Monday of May %s",
    (y, d) => expect(only({ month: 5, weekday: 1, nth: -1 }, y)).toEqual([d]),
  );
});

describe("Easter offset rule", () => {
  // Mothering Sunday (UK/IE) = western Easter - 21 days.
  it.each(each(["2026-03-15", "2027-03-07", "2028-03-26", "2029-03-11", "2030-03-31"]))(
    "western Easter -21 in %s",
    (y, d) => expect(only({ easter: "western", offset_days: -21 }, y)).toEqual([d]),
  );
  // Orthodox Easter Monday = orthodox Easter + 1.
  it.each(each(["2026-04-13", "2027-05-03", "2028-04-17", "2029-04-09", "2030-04-29"]))(
    "orthodox Easter +1 in %s",
    (y, d) => expect(only({ easter: "orthodox", offset_days: 1 }, y)).toEqual([d]),
  );
  it("orthodox Easter +0 differs from western in 2027", () => {
    expect(only({ easter: "orthodox", offset_days: 0 }, 2027)).toEqual(["2027-05-02"]);
    expect(only({ easter: "western", offset_days: 0 }, 2027)).toEqual(["2027-03-28"]);
  });
  it("Ascension Day (western +39) 2027 is 6 May", () => {
    expect(only({ easter: "western", offset_days: 39 }, 2027)).toEqual(["2027-05-06"]);
  });
});

describe("Mother's Day 2027 seed rules", () => {
  const table: ImportantDaysTable = {
    v: 1,
    rules: [
      { key: "mothers_day", countries: ["NL", "US"], rule: { month: 5, weekday: 7, nth: 2 } },
      { key: "mothers_day", countries: ["MX"], rule: { fixed: "05-10" } },
      { key: "mothers_day", countries: ["PL"], rule: { fixed: "05-26" } },
      { key: "mothers_day", countries: ["EG"], rule: { fixed: "03-21" } },
      { key: "mothers_day", countries: ["GB"], rule: { easter: "western", offset_days: -21 } },
      { key: "mothers_day", countries: ["FR"], rule: { month: 5, weekday: 7, nth: -1 } },
    ],
  };
  const expected: Record<string, string> = {
    NL: "2027-05-09",
    GB: "2027-03-07",
    FR: "2027-05-30",
    MX: "2027-05-10",
    PL: "2027-05-26",
    EG: "2027-03-21",
  };
  it.each(Object.entries(expected))("%s", (country, date) => {
    expect(daysInRange(table, country, "2027-01-01", "2027-12-31")).toEqual([
      { date, kind: "important_day", name_key: "day.mothers_day" },
    ]);
  });
});

describe("FR Mother's Day Pentecost exception", () => {
  const table: ImportantDaysTable = {
    v: 1,
    rules: [
      { key: "mothers_day", countries: ["FR", "MA"], rule: { month: 5, weekday: 7, nth: -1 } },
    ],
  };
  const fr = (y: number) =>
    daysInRange(table, "FR", `${y}-01-01`, `${y}-12-31`).map((d) => d.date);

  // Easter 2023-04-09 -> Pentecost 2023-05-28 = last Sunday of May; Mother's Day was 4 June 2023.
  // Easter 2034-04-09 -> Pentecost 2034-05-28 = last Sunday of May -> 4 June 2034.
  it("moves to the first Sunday of June when the last Sunday of May is Pentecost (2023)", () => {
    expect(fr(2023)).toEqual(["2023-06-04"]);
  });
  it("moves to the first Sunday of June in 2034", () => {
    expect(fr(2034)).toEqual(["2034-06-04"]);
  });
  it.each(each(["2026-05-31", "2027-05-30", "2028-05-28", "2029-05-27", "2030-05-26"]))(
    "stays on the last Sunday of May when no collision (%s)",
    (y, d) => expect(fr(y)).toEqual([d]),
  );
  it("does not apply to other countries with the same rule (MA 2023 stays 28 May)", () => {
    expect(daysInRange(table, "MA", "2023-01-01", "2023-12-31").map((d) => d.date)).toEqual([
      "2023-05-28",
    ]);
  });
  it("does not apply to other keys in FR", () => {
    const t: ImportantDaysTable = {
      v: 1,
      rules: [{ key: "other_day", countries: ["FR"], rule: { month: 5, weekday: 7, nth: -1 } }],
    };
    expect(daysInRange(t, "FR", "2023-01-01", "2023-12-31").map((d) => d.date)).toEqual([
      "2023-05-28",
    ]);
  });
});

describe("daysInRange", () => {
  const table: ImportantDaysTable = {
    v: 1,
    rules: [
      { key: "fathers_day", countries: ["US", "NL"], rule: { month: 6, weekday: 7, nth: 3 } },
      { key: "mothers_day", countries: ["US", "NL"], rule: { month: 5, weekday: 7, nth: 2 } },
      { key: "new_year_eve", countries: ["US"], rule: { fixed: "12-31" } },
      { key: "new_year", countries: ["US"], rule: { fixed: "01-01" } },
    ],
  };

  it("returns place-file shaped items sorted by date", () => {
    expect(daysInRange(table, "US", "2027-05-01", "2027-06-30")).toEqual([
      { date: "2027-05-09", kind: "important_day", name_key: "day.mothers_day" },
      { date: "2027-06-20", kind: "important_day", name_key: "day.fathers_day" },
    ]);
  });
  it("includes both endpoints", () => {
    expect(daysInRange(table, "US", "2027-05-09", "2027-05-09")).toHaveLength(1);
    expect(daysInRange(table, "US", "2027-05-10", "2027-06-20")).toHaveLength(1);
  });
  it("spans a year boundary and sorts across it", () => {
    expect(daysInRange(table, "US", "2026-12-20", "2027-01-10").map((d) => d.date)).toEqual([
      "2026-12-31",
      "2027-01-01",
    ]);
  });
  it("returns [] for a country with no rules and for an empty range", () => {
    expect(daysInRange(table, "ZZ", "2027-01-01", "2027-12-31")).toEqual([]);
    expect(daysInRange(table, "US", "2027-07-01", "2027-07-02")).toEqual([]);
    expect(daysInRange(table, "US", "2027-07-02", "2027-07-01")).toEqual([]);
  });
  it("covers a 60 day window like the pipeline uses", () => {
    expect(daysInRange(table, "NL", "2027-04-20", "2027-06-18").map((d) => d.name_key)).toEqual([
      "day.mothers_day",
    ]);
  });
});
