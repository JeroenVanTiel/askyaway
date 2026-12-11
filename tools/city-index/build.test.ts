import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { buildIndex, LANDS, landOf, loadIndexValidator, reliefs, selectAlternates, type CityIndex } from "./build.ts";

const here = dirname(fileURLToPath(import.meta.url));
const cities = readFileSync(join(here, "test-data", "sample-cities1000.txt"), "utf8");
const admin1 = readFileSync(join(here, "test-data", "sample-admin1CodesASCII.txt"), "utf8");
const NOW = new Date("2026-01-01T00:00:00Z");

describe("selectAlternates", () => {
  it("keeps plain Latin variants and drops other scripts, codes and the name itself", () => {
    const out = selectAlternates("Köln", "Koeln", "KLN,Cologne,Keulen,Кельн,Köln,Koln,Template:x,Kolonia", 3_000_000);
    expect(out).toContain("koeln");
    expect(out).toContain("cologne");
    expect(out).toContain("keulen");
    expect(out).not.toContain("кельн");
    expect(out).not.toContain("kln");
    expect(out).not.toContain("koln");
    expect(out.some((a) => a.includes(":"))).toBe(false);
  });

  it("drops alternates that are prefixes of the name or of another kept alternate", () => {
    const out = selectAlternates("Springfield", "Springfield", "Spring,Springf,Sprngfld,Springfeld", 500_000);
    expect(out).not.toContain("spring");
    expect(out).not.toContain("springf");
    expect(out).toContain("springfeld");
  });

  it("caps alternates by population tier", () => {
    const many = Array.from({ length: 40 }, (_, i) => `Name${String.fromCharCode(97 + (i % 26))}${i}x`).join(",");
    expect(selectAlternates("Zed", "Zed", many, 500).length).toBeLessThanOrEqual(3);
  });
});

describe("buildIndex", () => {
  const index: CityIndex = buildIndex(cities, admin1, { now: NOW });

  it("validates against city-index.v1", () => {
    const validate = loadIndexValidator();
    expect(validate(index), JSON.stringify(validate.errors)).toBe(true);
  });

  it("emits every input row sorted by population descending", () => {
    expect(index.cities).toHaveLength(8);
    const pops = index.cities.map((c) => c[8]);
    expect(pops).toEqual([...pops].sort((a, b) => b - a));
  });

  it("maps admin1 and tz through lookup tables, null when admin1 unknown", () => {
    const vancouver = index.cities.find((c) => c[0] === 6173331)!;
    expect(index.admin1[vancouver[4]!]).toBe("British Columbia");
    expect(index.tz[vancouver[7]]).toBe("America/Vancouver");
    expect(vancouver.slice(1, 4)[0]).toBe("Vancouver");
    expect(vancouver[3]).toBe("CA");
    const sorland = index.cities.find((c) => c[0] === 3137469)!;
    expect(sorland[4]).toBeNull();
  });

  it("folds the search key: name first, then alternates", () => {
    const tromso = index.cities.find((c) => c[0] === 3133895)!;
    expect(tromso[1]).toBe("Tromsø");
    expect(tromso[2].split("|")[0]).toBe("tromso");
    const koln = index.cities.find((c) => c[0] === 2886242)!;
    expect(koln[2].split("|")).toContain("keulen");
  });

  it("rounds coordinates to 4 decimals", () => {
    const vancouver = index.cities.find((c) => c[0] === 6173331)!;
    expect(vancouver[5]).toBe(49.2497);
    expect(vancouver[6]).toBe(-123.1193);
  });

  it("omits alternates when asked", () => {
    const bare = buildIndex(cities, admin1, { now: NOW, alternates: false });
    for (const c of bare.cities) expect(c[2]).not.toContain("|");
  });

  it("drops cities below minPopulation", () => {
    const big = buildIndex(cities, admin1, { now: NOW, minPopulation: 100_000 });
    expect(big.cities.length).toBeGreaterThan(0);
    expect(big.cities.length).toBeLessThan(8);
    for (const c of big.cities) expect(c[8]).toBeGreaterThanOrEqual(100_000);
  });

  describe("drops GeoNames junk (owner, 2026-12-06)", () => {
    const row = (id: number, name: string, pop: number) =>
      [id, name, name, "", "19.4", "-99.1", "P", "PPL", "MX", "", "09", "", "", "", String(pop), "", "2240", "America/Mexico_City", "2024-01-01"].join("\t");
    const build = (...rows: string[]) => buildIndex(rows.join("\n"), admin1, { now: NOW, alternates: false });

    it("drops rows that GeoNames marks as duplicates or that carry a URL in the name", () => {
      const out = build(row(1, "Redford DUPLICATE OF https://www.geonames.org/5006917/redford.html", 49504), row(2, "Toluca", 489333));
      expect(out.cities.map((c) => c[1])).toEqual(["Toluca"]);
    });

    it("drops placeholder names (Ninguno = 'none')", () => {
      const out = build(row(3, "Ninguno [CERESO]", 2010), row(4, "Ninguno", 1500), row(5, "Toluca", 489333));
      expect(out.cities.map((c) => c[1])).toEqual(["Toluca"]);
    });

    it("strips a bracketed type label but keeps the place and its parentheses", () => {
      const out = build(row(6, "Real del Valle (El Paraíso) [Fraccionamiento]", 13949), row(7, "Frankfurt (Oder)", 57000));
      expect(out.cities.map((c) => c[1])).toEqual(["Frankfurt (Oder)", "Real del Valle (El Paraíso)"]);
      expect(out.cities[1]![2]).toBe("real del valle (el paraiso)");
    });

    it("keeps real places without a population figure", () => {
      expect(build(row(8, "Al Karāmah", 0)).cities.map((c) => c[1])).toEqual(["Al Karāmah"]);
    });
  });

  it("is deterministic for a fixed clock", () => {
    expect(JSON.stringify(buildIndex(cities, admin1, { now: NOW }))).toBe(JSON.stringify(index));
  });
});

describe("land (sky art v3 grounds)", () => {
  it("city from 250,000 people, then mountains from 1,500 m or 500 m of relief, else hills", () => {
    expect(landOf(250_000, 2000, 900)).toBe("city");
    expect(landOf(249_999, 1500, 0)).toBe("mountains");
    expect(landOf(1000, 200, 500)).toBe("mountains");
    expect(landOf(1000, 1499, 499)).toBe("hills");
    expect(landOf(1000, null, 0)).toBe("hills");
  });
  it("coast comes before mountains, dunes after them", () => {
    expect(landOf(250_000, 0, 0, true, true)).toBe("city");
    expect(landOf(1000, 2000, 0, true)).toBe("coast");
    expect(landOf(1000, 2000, 0, false, true)).toBe("mountains");
    expect(landOf(1000, 300, 0, false, true)).toBe("dunes");
  });
  it("relief is the highest neighbour within 20 km minus the place itself; sea and missing terrain count as none", () => {
    const at = (lat: number, lon: number, dem: number | null) => ({ lat, lon, dem });
    // 0.15 degrees of latitude is about 17 km, 0.2 about 22 km.
    expect(reliefs([at(47, 11, 600), at(47.15, 11, 1400), at(47.2, 11, 3000)])).toEqual([800, 1600, 0]);
    expect(reliefs([at(47, 11, null), at(47.01, 11, 900)])).toEqual([0, 0]);
  });
  it("writes a land code into column 9 of every row", () => {
    const built = buildIndex(cities, admin1, { now: NOW });
    for (const row of built.cities) expect(LANDS[row[9]]).toBeDefined();
    const vancouver = built.cities.find((r) => r[0] === 6173331)!;
    expect(LANDS[vancouver[9]]).toBe("city");
  });
  it("takes coast and desert from the geography", () => {
    const built = buildIndex(cities, admin1, { now: NOW, geography: { coast: () => true, desert: () => false } });
    expect(built.cities.filter((r) => r[8] < 250_000).every((r) => LANDS[r[9]] === "coast")).toBe(true);
  });
});
