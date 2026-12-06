import { MAX_PLACE_MOMENTS, publishedMoments, pushMoments, type MomentSender } from "../process-city.ts";
import { MAX_PLACE_FILE_BYTES, placeKey, type CityMeta } from "../build.ts";
import type { Env } from "../env.ts";
import { loadEventLog, recordMoments, saveEventLog } from "../event-log.ts";
import { dedupeMoments, evaluateEarthquakes, type Moment, type QuakeEvent } from "../moments/index.ts";
import { listActiveCityIds } from "../registry.ts";

export const USGS_ALL_HOUR = "https://earthquake.usgs.gov/earthquakes/feed/v1.0/summary/all_hour.geojson";
/** Below the smallest rule threshold (M4.0 within 50 km); the rules apply the exact limits. */
export const MIN_WATCH_MAG = 4.0;
const TIMEOUT_MS = 5000;

export interface EarthquakeDeps {
  env: Pick<Env, "REGISTRY" | "PLACES">;
  fetcher: typeof fetch;
  lookup: (id: string) => CityMeta | null;
  sender: MomentSender;
  onPushError?: (cityId: string, momentId: string, error: unknown) => void;
}

interface UsgsFeature {
  id?: string;
  properties?: { mag?: number | null; time?: number };
  geometry?: { coordinates?: number[] };
}

export async function fetchQuakes(fetcher: typeof fetch): Promise<QuakeEvent[]> {
  const res = await fetcher(USGS_ALL_HOUR, { signal: AbortSignal.timeout(TIMEOUT_MS) });
  if (!res.ok) throw new Error(`usgs answered ${res.status}`);
  const body = (await res.json()) as { features?: UsgsFeature[] };
  const quakes: QuakeEvent[] = [];
  for (const f of body.features ?? []) {
    const [lon, lat] = f.geometry?.coordinates ?? [];
    const mag = f.properties?.mag;
    const time = f.properties?.time;
    if (!f.id || typeof mag !== "number" || typeof time !== "number" || typeof lat !== "number" || typeof lon !== "number") continue;
    if (mag >= MIN_WATCH_MAG) quakes.push({ id: f.id, mag, lat, lon, timeMs: time });
  }
  return quakes;
}

/** Adds moments to the stored place file without rebuilding it (no weather call); keeps generated_at. */
async function addToPlaceFile(places: Env["PLACES"], cityId: string, moments: Moment[], nowMs: number): Promise<void> {
  const obj = await places.get(placeKey(cityId));
  if (!obj) return;
  const file = JSON.parse(await obj.text()) as { moments?: Moment[] };
  file.moments = publishedMoments([...moments, ...(file.moments ?? [])], nowMs).slice(0, MAX_PLACE_MOMENTS);
  const body = JSON.stringify(file);
  if (new TextEncoder().encode(body).length >= MAX_PLACE_FILE_BYTES) return; // the next rebuild trims it
  await places.put(placeKey(cityId), body, {
    httpMetadata: { contentType: "application/json" },
    customMetadata: obj.customMetadata,
  });
}

/**
 * earthquake_watch (every 10 minutes): USGS all_hour feed against the active cities (haversine).
 * The feed repeats an event for an hour, so ids (city, type, date, event) make repeats no-ops.
 */
export async function earthquakeWatch(deps: EarthquakeDeps, nowMs: number): Promise<{ moments: number; pushed: number }> {
  const quakes = await fetchQuakes(deps.fetcher);
  if (quakes.length === 0) return { moments: 0, pushed: 0 };

  let moments = 0;
  let pushed = 0;
  for (const id of await listActiveCityIds(deps.env.REGISTRY, nowMs)) {
    const city = deps.lookup(id);
    if (!city) continue;
    const candidates = evaluateEarthquakes(city, nowMs, quakes);
    if (candidates.length === 0) continue;
    const log = await loadEventLog(deps.env.PLACES, id, nowMs);
    const fresh = dedupeMoments(candidates, log.moments, nowMs);
    if (fresh.length === 0) continue;
    await addToPlaceFile(deps.env.PLACES, id, fresh, nowMs);
    recordMoments(log, fresh);
    await saveEventLog(deps.env.PLACES, id, log, nowMs);
    moments += fresh.length;
    pushed += await pushMoments(deps, id, fresh);
  }
  return { moments, pushed };
}
