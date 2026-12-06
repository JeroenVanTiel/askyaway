import type { Env } from "../env.ts";
import { listActiveCityIds } from "../registry.ts";

/** Cloudflare Queues accept at most 100 messages per sendBatch. */
export const QUEUE_BATCH_SIZE = 100;

/**
 * refresh_active_cities (every 3 hours): fans active cities out to the rebuild queue. The queue
 * consumer rebuilds each city, evaluates its moment rules and sends the push messages, so one cron
 * invocation never has to do every city's upstream calls itself.
 */
export async function refreshActiveCities(env: Pick<Env, "REGISTRY" | "REBUILD_QUEUE">, nowMs: number): Promise<{ queued: number }> {
  const ids = await listActiveCityIds(env.REGISTRY, nowMs);
  for (let i = 0; i < ids.length; i += QUEUE_BATCH_SIZE) {
    await env.REBUILD_QUEUE.sendBatch(ids.slice(i, i + QUEUE_BATCH_SIZE).map((city_id) => ({ body: { city_id, refresh: true as const } })));
  }
  return { queued: ids.length };
}
