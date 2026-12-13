import type { MessageBatch } from "@cloudflare/workers-types";
import { buildAndStore, placeKey, type BuildDeps, type CityMeta } from "./build.ts";
import type { Env, RebuildMessage } from "./env.ts";
import { loadGdacsAreas } from "./hazards/gdacs.ts";
import { cityJobDeps } from "./jobs.ts";
import { readCheckins, recordCheckin } from "./checkin.ts";
import { createMetrics, readUpstreamCalls } from "./metrics.ts";
import { processCity } from "./process-city.ts";
import { countActiveCities, countPlaceFiles, recordRequest } from "./registry.ts";

// Public API (schemas/pipeline-v1.yaml). Everything is read-only except the anonymous M3 check-in,
// which adds one to an aggregate count. No request body is ever read.
export const ROUTES = [
  { method: "GET", name: "getPlaceFile", pattern: /^\/v1\/places\/([^/]+)\.json$/ },
  { method: "GET", name: "getHealth", pattern: /^\/v1\/health$/ },
  { method: "POST", name: "postCheckin", pattern: /^\/v1\/checkin\/(day7|day30)\/(widget|card)\/(yes|no)$/ },
] as const;

export const FRESH_MS = 3 * 3600_000;
const DEFAULT_SYNC_BUILD_TIMEOUT_MS = 8000;
const RETRY_AFTER_SECONDS = 30;

const PLACE_HEADERS = {
  "Cache-Control": "public, max-age=900, stale-while-revalidate=10800",
  "Access-Control-Allow-Origin": "*",
  "Content-Type": "application/json",
};

export interface RouterDeps {
  /** City metadata for a numeric id, or null when the id is not in the GeoNames index. */
  lookup: (id: string) => CityMeta | null;
  fetcher?: typeof fetch;
  now?: () => number;
  syncBuildTimeoutMs?: number;
}

interface Ctx {
  waitUntil(promise: Promise<unknown>): void;
}

const errorResponse = (status: number, error: string, extra: Record<string, string> = {}): Response =>
  new Response(JSON.stringify({ error }), {
    status,
    headers: { "Content-Type": "application/json", "Access-Control-Allow-Origin": "*", "Cache-Control": "no-store", ...extra },
  });

const buildDepsFor = (env: Env, fetcher: typeof fetch): BuildDeps => ({
  fetcher,
  kv: env.REGISTRY,
  places: env.PLACES,
  openMeteoKey: env.OPEN_METEO_KEY,
  metUserAgent: env.MET_USER_AGENT,
});

/** generated_at is kept as R2 custom metadata so freshness needs no JSON parse. */
function isFresh(obj: { customMetadata?: Record<string, string>; uploaded: Date }, nowMs: number): boolean {
  const generated = Date.parse(obj.customMetadata?.generated_at ?? obj.uploaded.toISOString());
  return nowMs - generated < FRESH_MS;
}

class SyncBuildTimeout extends Error {}

export function createRouter(deps: RouterDeps) {
  const fetcher = deps.fetcher ?? ((input, init) => fetch(input, init));
  const now = deps.now ?? Date.now;
  const timeoutMs = deps.syncBuildTimeoutMs ?? DEFAULT_SYNC_BUILD_TIMEOUT_MS;

  async function getPlaceFile(rawId: string, env: Env, ctx?: Ctx): Promise<Response> {
    if (!/^[0-9]+$/.test(rawId)) return errorResponse(400, "invalid_city_id");
    const city = deps.lookup(rawId);
    if (!city) return errorResponse(404, "unknown_city");

    const track = (p: Promise<unknown>) => (ctx ? ctx.waitUntil(p) : void p.catch(() => {}));
    track(recordRequest(env.REGISTRY, city.id, now()).catch(() => {}));

    const existing = await env.PLACES.get(placeKey(city.id));
    if (existing) {
      if (!isFresh(existing, now())) track(Promise.resolve(env.REBUILD_QUEUE.send({ city_id: city.id })).catch(() => {}));
      return new Response(existing.body as unknown as BodyInit, { status: 200, headers: PLACE_HEADERS });
    }

    const metrics = createMetrics(env.REGISTRY, fetcher, now());
    let timer: ReturnType<typeof setTimeout> | undefined;
    try {
      const file = await Promise.race([
        buildAndStore(buildDepsFor(env, metrics.fetch), city, now()),
        new Promise<never>((_, reject) => {
          timer = setTimeout(() => reject(new SyncBuildTimeout()), timeoutMs);
        }),
      ]);
      return new Response(JSON.stringify(file), { status: 200, headers: PLACE_HEADERS });
    } catch {
      return errorResponse(503, "build_failed", { "Retry-After": String(RETRY_AFTER_SECONDS) });
    } finally {
      clearTimeout(timer);
      track(metrics.flush());
    }
  }

  async function getHealth(env: Env): Promise<Response> {
    const [active, files, calls, checkins] = await Promise.all([
      countActiveCities(env.REGISTRY, now()),
      countPlaceFiles(env.PLACES),
      readUpstreamCalls(env.REGISTRY, now()),
      readCheckins(env.REGISTRY),
    ]);
    return new Response(JSON.stringify({ version: env.BUILD_VERSION ?? "dev", active_cities_7d: active, place_files: files, upstream_calls_today: calls, checkins }), {
      status: 200,
      headers: { "Content-Type": "application/json", "Access-Control-Allow-Origin": "*", "Cache-Control": "no-store" },
    });
  }

  async function fetchHandler(request: Request, env: Env, ctx?: Ctx): Promise<Response> {
    const path = new URL(request.url).pathname;
    for (const route of ROUTES) {
      const m = route.pattern.exec(path);
      if (!m) continue;
      if (request.method !== route.method) {
        return new Response(null, { status: 405, headers: { Allow: route.method, "Access-Control-Allow-Origin": "*" } });
      }
      if (route.name === "postCheckin") {
        await recordCheckin(env.REGISTRY, m[1]!, m[2]!, m[3]!).catch(() => {});
        return new Response(null, { status: 204, headers: { "Access-Control-Allow-Origin": "*", "Cache-Control": "no-store" } });
      }
      return route.name === "getHealth" ? getHealth(env) : getPlaceFile(m[1]!, env, ctx);
    }
    return new Response("Not found", { status: 404, headers: { "Access-Control-Allow-Origin": "*", "Cache-Control": "no-store" } });
  }

  /**
   * Rebuild queue consumer. Stale-triggered messages refresh a city unless it was rebuilt since;
   * `refresh` messages (from the refresh_active_cities cron) always rebuild, evaluate moments and push.
   */
  async function queueHandler(batch: Pick<MessageBatch<RebuildMessage>, "messages">, env: Env): Promise<void> {
    const metrics = createMetrics(env.REGISTRY, fetcher, now());
    try {
      await handleBatch(batch, env, metrics.fetch);
    } finally {
      await metrics.flush();
    }
  }

  async function handleBatch(batch: Pick<MessageBatch<RebuildMessage>, "messages">, env: Env, fetcher: typeof fetch): Promise<void> {
    const areas = batch.messages.some((m) => m.body?.refresh === true) ? await loadGdacsAreas(fetcher, env) : [];
    for (const msg of batch.messages) {
      const id = msg.body?.city_id;
      const city = typeof id === "string" && /^[0-9]+$/.test(id) ? deps.lookup(id) : null;
      if (!city) {
        msg.ack();
        continue;
      }
      try {
        if (msg.body.refresh === true) {
          await processCity(cityJobDeps(env, fetcher, areas), city, now());
          msg.ack();
          continue;
        }
        const current = await env.PLACES.head(placeKey(city.id));
        if (!current || !isFresh(current, now())) await buildAndStore(buildDepsFor(env, fetcher), city, now());
        msg.ack();
      } catch {
        msg.retry();
      }
    }
  }

  return { fetch: fetchHandler, queue: queueHandler };
}
