// Reference city search over the city-index.v1 contract. No runtime dependencies; works in Node and
// browsers. The caller loads and gunzips the index file and passes the parsed object in.
import { fold } from "./fold.ts";

export { fold };

/** Row layout of city-index.v1: id, name, search key, country, admin1 idx, lat, lon, tz idx, population, land code. */
export type CityIndexRow = [number, string, string, string, number | null, number, number, number, number, number?];

/** Landscapes of the sky, by the land code in column 9. */
export const LANDS = ["hills", "mountains", "coast", "dunes", "city"] as const;
export type Land = (typeof LANDS)[number];

/** Land code to landscape; unknown or missing codes are hills. */
export const landOfCode = (code: number | undefined | null): Land => LANDS[code ?? 0] ?? "hills";

export interface CityIndexData {
  v: 1;
  generated_at: string;
  attribution: string;
  tz: string[];
  admin1: string[];
  cities: CityIndexRow[];
}

export interface CityResult {
  id: number;
  name: string;
  /** admin region name, null if unknown */
  admin1: string | null;
  /** ISO 3166 alpha-2 country code */
  country: string;
  lat: number;
  lon: number;
  /** IANA time zone, so callers can show local time */
  tz: string;
  population: number;
  /** Landscape drawn under the sky */
  land: Land;
}

export const DEFAULT_LIMIT = 10;

/**
 * Ranking (contract x-search): the query is trimmed, folded to lower-case ASCII, and matched as a
 * prefix of any '|' segment of the search key. Cities whose name (first segment) matches rank before
 * cities that only match an alternate name; within each group the index order applies, which is
 * population descending.
 */
export function createCitySearch(index: CityIndexData): (query: string, limit?: number) => CityResult[] {
  const { cities, admin1, tz } = index;

  const toResult = (row: CityIndexRow): CityResult => ({
    id: row[0],
    name: row[1],
    admin1: row[4] === null ? null : (admin1[row[4]] ?? null),
    country: row[3],
    lat: row[5],
    lon: row[6],
    tz: tz[row[7]] ?? "UTC",
    population: row[8],
    land: landOfCode(row[9]),
  });

  return (query: string, limit: number = DEFAULT_LIMIT): CityResult[] => {
    const q = fold(query.trim());
    if (q === "" || q.includes("|") || limit <= 0) return [];
    const needle = "|" + q;
    const byName: CityIndexRow[] = [];
    const byAlternate: CityIndexRow[] = [];
    for (const row of cities) {
      const key = row[2];
      if (key.startsWith(q)) {
        byName.push(row);
        if (byName.length >= limit) break; // the top `limit` are all name matches
      } else if (byAlternate.length < limit && key.includes(needle)) {
        byAlternate.push(row);
      }
    }
    return byName.concat(byAlternate).slice(0, limit).map(toResult);
  };
}
