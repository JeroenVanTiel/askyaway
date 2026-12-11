import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { gunzipSync } from "node:zlib";
import { afterAll, beforeAll, describe, expect, it, vi } from "vitest";
import { loadIndexValidator } from "../../../tools/city-index/build.ts";
import { createCitySearch, type CityIndexData } from "../src/index.ts";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..", "..");
const index: CityIndexData = JSON.parse(gunzipSync(readFileSync(join(root, "data", "city-index.v1.json.gz"))).toString("utf8"));
const golden: Array<{ query: string; expected_top_ids: number[]; note: string }> = JSON.parse(
  readFileSync(join(root, "fixtures", "city-search.json"), "utf8"),
);

const fetchStub = vi.fn(() => {
  throw new Error("network access is not allowed in search tests");
});

beforeAll(() => {
  vi.stubGlobal("fetch", fetchStub);
});
afterAll(() => {
  vi.unstubAllGlobals();
});

describe("shipped index", () => {
  it("validates against city-index.v1", () => {
    const validate = loadIndexValidator();
    expect(validate(index), JSON.stringify(validate.errors?.slice(0, 3))).toBe(true);
  });
});

describe("golden fixture", () => {
  const search = createCitySearch(index);

  it("has at least 15 cases including an empty-result case", () => {
    expect(golden.length).toBeGreaterThanOrEqual(15);
    expect(golden.some((c) => c.expected_top_ids.length === 0)).toBe(true);
  });

  for (const c of golden) {
    it(`${JSON.stringify(c.query)}: ${c.note}`, () => {
      const ids = search(c.query).map((r) => r.id);
      if (c.expected_top_ids.length === 0) expect(ids).toEqual([]);
      else expect(ids.slice(0, c.expected_top_ids.length)).toEqual(c.expected_top_ids);
    });
  }

  it("never touches the network", () => {
    for (const c of golden) search(c.query);
    expect(fetchStub).not.toHaveBeenCalled();
  });
});

describe("result shape", () => {
  it("returns id, name, admin1, country, lat, lon and tz", () => {
    const [first] = createCitySearch(index)("Vanc");
    expect(first).toMatchObject({
      id: 6173331,
      name: "Vancouver",
      admin1: "British Columbia",
      country: "CA",
      tz: "America/Vancouver",
    });
    expect(first!.lat).toBeCloseTo(49.2497, 4);
    expect(first!.lon).toBeCloseTo(-123.1193, 4);
  });

  it("honours the limit", () => {
    expect(createCitySearch(index)("a", 3)).toHaveLength(3);
  });
});

describe("ranking on a synthetic index", () => {
  // [id, name, key, country, admin1, lat, lon, tz, population]
  const tiny: CityIndexData = {
    v: 1,
    generated_at: "2026-01-01T00:00:00Z",
    attribution: "GeoNames (CC BY 4.0)",
    tz: ["UTC"],
    admin1: [],
    cities: [
      [1, "Bigville", "bigville|parisot", "AA", null, 0, 0, 0, 1000],
      [3, "Paris Big", "paris big", "AA", null, 0, 0, 0, 500],
      [2, "Paris Small", "paris small", "AA", null, 0, 0, 0, 10],
    ],
  };

  it("ranks name prefix before alternate prefix, then population", () => {
    // Index order is population descending, as the contract requires.
    const ids = createCitySearch(tiny)("paris").map((r) => r.id);
    expect(ids).toEqual([3, 2, 1]);
  });
});

describe("performance", () => {
  it("answers a 4-character query over the full index in under 20 ms", () => {
    const search = createCitySearch(index);
    search("vanc"); // warm up
    const times: number[] = [];
    for (const q of ["vanc", "lond", "sant", "mont", "kyiv"]) {
      const t0 = performance.now();
      search(q);
      times.push(performance.now() - t0);
    }
    times.sort((a, b) => a - b);
    expect(times[Math.floor(times.length / 2)]).toBeLessThan(20);
  });
});

describe("land (column 9)", () => {
  const index = (cities: CityIndexData["cities"]): CityIndexData => ({ v: 1, generated_at: "2026-01-01T00:00:00Z", attribution: "GeoNames (CC BY 4.0)", tz: ["UTC"], admin1: [], cities });
  it("maps the land code to a landscape; missing or unknown codes are hills", () => {
    const search = createCitySearch(index([
      [1, "Alpa", "alpa", "AA", null, 0, 0, 0, 30, 1],
      [2, "Alpb", "alpb", "AA", null, 0, 0, 0, 20, 4],
      [3, "Alpc", "alpc", "AA", null, 0, 0, 0, 10],
      [4, "Alpd", "alpd", "AA", null, 0, 0, 0, 5, 9],
    ]));
    expect(search("alp").map((c) => c.land)).toEqual(["mountains", "city", "hills", "hills"]);
  });
});
