import type { HazardAlert } from "../moments/index.ts";

// GDACS orange/red alerts as hazard_alert moments. Behind the flag `hazards_gdacs` (default off,
// OQ-04: the licence is still to be confirmed). With the flag off nothing is fetched.
//
// Assumption: the adapter reads GeoJSON features with properties { eventtype, eventid, alertlevel }
// and Polygon/MultiPolygon geometry (the GDACS event-list "MAP" feed). Point features carry no
// area and are ignored. No live recording exists yet, so verify the feed shape before enabling.
export const GDACS_URL = "https://www.gdacs.org/gdacsapi/api/events/geteventlist/MAP?alertlevel=Orange;Red";
const TIMEOUT_MS = 5000;

type Ring = number[][];
export type GdacsGeometry = { type: "Polygon"; coordinates: Ring[] } | { type: "MultiPolygon"; coordinates: Ring[][] };

export interface GdacsArea {
  /** `<eventtype>-<eventid>`, e.g. TC-1001. */
  id: string;
  level: "orange" | "red";
  geometry: GdacsGeometry;
}

export interface GdacsFlags {
  hazards_gdacs?: string;
}

export const isGdacsEnabled = (env: GdacsFlags): boolean => ["true", "on", "1"].includes((env.hazards_gdacs ?? "").toLowerCase());

/** Ray casting on one ring; coordinates are [lon, lat]. */
function inRing(ring: Ring, lon: number, lat: number): boolean {
  let inside = false;
  for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    const [xi, yi] = ring[i]!;
    const [xj, yj] = ring[j]!;
    if (yi! > lat !== yj! > lat && lon < ((xj! - xi!) * (lat - yi!)) / (yj! - yi!) + xi!) inside = !inside;
  }
  return inside;
}

const inPolygon = (rings: Ring[], lon: number, lat: number): boolean =>
  rings.length > 0 && inRing(rings[0]!, lon, lat) && !rings.slice(1).some((hole) => inRing(hole, lon, lat));

export function pointInGeometry(g: GdacsGeometry, lon: number, lat: number): boolean {
  return g.type === "Polygon" ? inPolygon(g.coordinates, lon, lat) : g.coordinates.some((p) => inPolygon(p, lon, lat));
}

interface Feature {
  properties?: { eventid?: number | string; eventtype?: string; alertlevel?: string };
  geometry?: { type?: string; coordinates?: unknown };
}

/** Fetches orange/red areas, or [] when the flag is off or GDACS fails. One call serves a whole job run. */
export async function loadGdacsAreas(fetcher: typeof fetch, flags: GdacsFlags): Promise<GdacsArea[]> {
  if (!isGdacsEnabled(flags)) return [];
  try {
    const res = await fetcher(GDACS_URL, { signal: AbortSignal.timeout(TIMEOUT_MS) });
    if (!res.ok) return [];
    const body = (await res.json()) as { features?: Feature[] };
    if (!Array.isArray(body.features)) return [];
    const areas: GdacsArea[] = [];
    for (const f of body.features) {
      const level = f.properties?.alertlevel?.toLowerCase();
      const type = f.geometry?.type;
      if ((level !== "orange" && level !== "red") || (type !== "Polygon" && type !== "MultiPolygon")) continue;
      if (!Array.isArray(f.geometry?.coordinates)) continue;
      areas.push({
        id: `${f.properties?.eventtype ?? "XX"}-${f.properties?.eventid ?? "0"}`,
        level,
        geometry: f.geometry as GdacsGeometry,
      });
    }
    return areas;
  } catch {
    return [];
  }
}

export function alertsForCity(areas: GdacsArea[], city: { lat: number; lon: number }): HazardAlert[] {
  return areas.filter((a) => pointInGeometry(a.geometry, city.lon, city.lat)).map((a) => ({ id: a.id, level: a.level }));
}
