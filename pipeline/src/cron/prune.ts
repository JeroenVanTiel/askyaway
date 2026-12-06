import { placeKey } from "../build.ts";
import type { Env } from "../env.ts";
import { eventLogKey, trimEventLog, type EventLog } from "../event-log.ts";
import { REQUEST_PREFIX, listIdleCityIds } from "../registry.ts";

/**
 * prune (daily): removes place files, event logs and registry entries of cities not requested for
 * 30 days, then trims the remaining event logs to 130 days.
 */
export async function prune(env: Pick<Env, "REGISTRY" | "PLACES">, nowMs: number): Promise<{ pruned: number; trimmed: number }> {
  const idle = await listIdleCityIds(env.REGISTRY, nowMs);
  for (const id of idle) {
    await env.PLACES.delete([placeKey(id), eventLogKey(id)]);
    await env.REGISTRY.delete(`${REQUEST_PREFIX}${id}`);
  }

  let trimmed = 0;
  let cursor: string | undefined;
  do {
    const page = await env.PLACES.list({ prefix: "events/", cursor });
    for (const o of page.objects) {
      const obj = await env.PLACES.get(o.key);
      if (!obj) continue;
      let log: EventLog;
      try {
        log = JSON.parse(await obj.text()) as EventLog;
      } catch {
        continue;
      }
      const before = log.snow.length + log.moments.length;
      trimEventLog(log, nowMs);
      if (log.snow.length + log.moments.length === before) continue;
      await env.PLACES.put(o.key, JSON.stringify(log), { httpMetadata: { contentType: "application/json" } });
      trimmed++;
    }
    cursor = page.truncated ? page.cursor : undefined;
  } while (cursor);
  return { pruned: idle.length, trimmed };
}
