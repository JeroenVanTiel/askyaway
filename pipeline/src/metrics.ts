import type { KVNamespace } from "@cloudflare/workers-types";

// Upstream call counters for the cost signal (NFR-003, NFR-004): one KV object per UTC day holding
// aggregate counts per upstream. No per-client data, no city ids, no URLs. Counting is approximate:
// concurrent invocations can overwrite each other's increments, which is fine for a cost signal.
const TTL_SECONDS = 3 * 86_400;

export type Upstream = "open_meteo" | "open_meteo_archive" | "met_norway" | "nager" | "usgs" | "gdacs" | "fcm" | "google_oauth";

const HOSTS: Record<string, Upstream> = {
  "api.open-meteo.com": "open_meteo",
  "customer-api.open-meteo.com": "open_meteo",
  "archive-api.open-meteo.com": "open_meteo_archive",
  "api.met.no": "met_norway",
  "date.nager.at": "nager",
  "earthquake.usgs.gov": "usgs",
  "www.gdacs.org": "gdacs",
  "fcm.googleapis.com": "fcm",
  "oauth2.googleapis.com": "google_oauth",
};

export const classifyUpstream = (url: URL): Upstream | null => HOSTS[url.hostname] ?? null;

export const metricsKey = (nowMs: number): string => `metrics:${new Date(nowMs).toISOString().slice(0, 10)}`;

export async function readUpstreamCalls(kv: Pick<KVNamespace, "get">, nowMs: number): Promise<Record<string, number>> {
  try {
    const raw = await kv.get(metricsKey(nowMs));
    return raw ? (JSON.parse(raw) as Record<string, number>) : {};
  } catch {
    return {};
  }
}

/** Wraps a fetcher to count calls per upstream; `flush` adds them to today's aggregate (once per invocation). */
export function createMetrics(kv: Pick<KVNamespace, "get" | "put">, inner: typeof fetch, nowMs: number) {
  const counts: Record<string, number> = {};
  const counted = (async (input: RequestInfo | URL, init?: RequestInit) => {
    const raw = typeof input === "string" ? input : input instanceof URL ? input.href : input.url;
    let upstream: Upstream | null = null;
    try {
      upstream = classifyUpstream(new URL(raw));
    } catch {
      // not an absolute URL: not an upstream
    }
    if (upstream) counts[upstream] = (counts[upstream] ?? 0) + 1;
    return inner(input, init);
  }) as typeof fetch;

  async function flush(): Promise<void> {
    if (Object.keys(counts).length === 0) return;
    try {
      const total = await readUpstreamCalls(kv, nowMs);
      for (const [k, n] of Object.entries(counts)) total[k] = (total[k] ?? 0) + n;
      await kv.put(metricsKey(nowMs), JSON.stringify(total), { expirationTtl: TTL_SECONDS });
      for (const k of Object.keys(counts)) delete counts[k];
    } catch {
      // The counters are a signal, never a reason to fail a job.
    }
  }
  return { fetch: counted, flush };
}
