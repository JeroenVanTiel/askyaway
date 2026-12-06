import { describe, expect, it } from "vitest";
import { gzipSync } from "node:zlib";
import { createCitySearch } from "@meanwhile/city-search";
import { CITY_INDEX_URL, loadCityIndex } from "./city-index.ts";

const small = {
  v: 1,
  generated_at: "2026-01-01T00:00:00Z",
  attribution: "test",
  tz: ["America/Vancouver"],
  admin1: ["British Columbia"],
  cities: [[6173331, "Vancouver", "vancouver", "CA", 0, 49.24966, -123.11934, 0, 600000]],
};

describe("loadCityIndex", () => {
  it("fetches the gzipped index from this site and decompresses it in the browser", async () => {
    let url = "";
    const index = await loadCityIndex(async (u) => {
      url = String(u);
      return new Response(gzipSync(JSON.stringify(small)));
    });
    expect(url).toBe(CITY_INDEX_URL);
    expect(CITY_INDEX_URL).toBe("/city-index.v1.json.gz");
    expect(index.cities).toHaveLength(1);
    expect(createCitySearch(index)("vanc")[0]?.name).toBe("Vancouver");
  });

  it("rejects when the file cannot be fetched", async () => {
    await expect(loadCityIndex(async () => new Response("nope", { status: 404 }))).rejects.toThrow(/404/);
  });
});
