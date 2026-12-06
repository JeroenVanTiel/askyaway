import type { KVNamespace, R2Bucket } from "@cloudflare/workers-types";
import { addDays } from "./days.ts";

// KV registry: `req:<city_id>` holds the date (YYYY-MM-DD, UTC) the city was last requested. The
// date is the only thing stored: no counters, no client data (spec 7.2, section 9). The date is
// also kept as KV metadata so counting active cities needs one list call, not one get per city.
export const REQUEST_PREFIX = "req:";
export const ACTIVE_WINDOW_DAYS = 7;

export const utcDate = (ms: number): string => new Date(ms).toISOString().slice(0, 10);

/** Records last_requested_at at date resolution; writes only when the date changes. */
export async function recordRequest(kv: KVNamespace, cityId: string, nowMs: number): Promise<void> {
  const date = utcDate(nowMs);
  const key = `${REQUEST_PREFIX}${cityId}`;
  if ((await kv.get(key)) === date) return;
  await kv.put(key, date, { metadata: { d: date } });
}

/** Cities requested within the last 7 days (today included). */
export async function countActiveCities(kv: KVNamespace, nowMs: number): Promise<number> {
  const cutoff = addDays(utcDate(nowMs), -(ACTIVE_WINDOW_DAYS - 1));
  let count = 0;
  let cursor: string | undefined;
  do {
    const page = await kv.list<{ d?: string }>({ prefix: REQUEST_PREFIX, cursor });
    for (const k of page.keys) if (k.metadata?.d && k.metadata.d >= cutoff) count++;
    cursor = page.list_complete ? undefined : page.cursor;
  } while (cursor);
  return count;
}

export async function countPlaceFiles(bucket: R2Bucket): Promise<number> {
  let count = 0;
  let cursor: string | undefined;
  do {
    const page = await bucket.list({ prefix: "places/", cursor });
    count += page.objects.length;
    cursor = page.truncated ? page.cursor : undefined;
  } while (cursor);
  return count;
}
