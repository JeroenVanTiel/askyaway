// Loads the offline city index (city-index.v1, 6.7 MB gzipped). Only the place page calls this, and
// only when the search is first used. The file is a static asset of this site, so searching never
// leaves the browser (REQ-PLC-002).
import type { CityIndexData } from "@meanwhile/city-search";

export const CITY_INDEX_URL = "/city-index.v1.json.gz";

export async function loadCityIndex(fetchFn: (url: string) => Promise<Response> = (u) => fetch(u)): Promise<CityIndexData> {
  const res = await fetchFn(CITY_INDEX_URL);
  if (!res.ok || !res.body) throw new Error(`city index request failed: ${res.status}`);
  const text = await new Response(res.body.pipeThrough(new DecompressionStream("gzip"))).text();
  return JSON.parse(text) as CityIndexData;
}
