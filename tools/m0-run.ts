// M0 exit run (T044): request 500 sample cities from a pipeline deployment, check that every place
// file validates, and record duration and upstream call totals. The real run needs a staging
// deploy (Cloudflare account) and is NOT done in S06; `--mock` exercises this tool against an
// in-process fake pipeline so the tool itself is tested.
//
// Usage:
//   npx tsx tools/m0-run.ts --mock [--cities 500]
//   npx tsx tools/m0-run.ts --base-url https://<staging-host> [--cities 500] [--concurrency 10]
//        [--refreshes-per-day 8] [--price-per-1k-calls-eur <n>]
import { readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { gunzipSync } from "node:zlib";
import Ajv2020 from "ajv/dist/2020.js";
import addFormats from "ajv-formats";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");

export const DEFAULT_CITY_COUNT = 500;
/** Sample is spread over this many of the most populous cities, so it is realistic and deterministic. */
const SAMPLE_POOL = 20_000;
// NFR-003 targets in EUR per month; MAU levels from the spec.
export const NFR_003 = [
  { mau: 1_000, maxEurPerMonth: 60 },
  { mau: 100_000, maxEurPerMonth: 250 },
] as const;

/** Deterministic spread of `count` city ids over the most populous cities of the index. */
export function sampleCityIds(indexRows: Array<{ id: number; population: number }>, count: number): string[] {
  const pool = [...indexRows].sort((a, b) => b.population - a.population || a.id - b.id).slice(0, SAMPLE_POOL);
  const n = Math.min(count, pool.length);
  const step = pool.length / n;
  return Array.from({ length: n }, (_, i) => String(pool[Math.floor(i * step)]!.id));
}

export function loadIndexRows(): Array<{ id: number; population: number }> {
  const data = JSON.parse(gunzipSync(readFileSync(join(root, "data", "city-index.v1.json.gz"))).toString("utf8")) as {
    cities: Array<[number, string, string, string, number | null, number, number, number, number]>;
  };
  return data.cities.map((r) => ({ id: r[0], population: r[8] }));
}

export function placeFileValidator(): (v: unknown) => boolean {
  const ajv = new Ajv2020({ allErrors: true });
  addFormats(ajv);
  return ajv.compile(JSON.parse(readFileSync(join(root, "schemas", "place-file.v1.schema.json"), "utf8")));
}

export interface M0Options {
  baseUrl: string;
  ids: string[];
  concurrency: number;
  fetcher: typeof fetch;
  validate: (v: unknown) => boolean;
  now?: () => number;
}

export interface M0Report {
  requested: number;
  ok: number;
  failed: Array<{ id: string; reason: string }>;
  durationMs: number;
  p50Ms: number;
  p95Ms: number;
  upstreamCalls: Record<string, number>;
  oversize: number;
}

const percentile = (sorted: number[], p: number): number => (sorted.length === 0 ? 0 : sorted[Math.min(sorted.length - 1, Math.ceil(p * sorted.length) - 1)]!);

async function health(o: M0Options): Promise<Record<string, number>> {
  const res = await o.fetcher(`${o.baseUrl}/v1/health`);
  if (!res.ok) throw new Error(`health answered ${res.status}`);
  return ((await res.json()) as { upstream_calls_today?: Record<string, number> }).upstream_calls_today ?? {};
}

export async function runM0(o: M0Options): Promise<M0Report> {
  const now = o.now ?? Date.now;
  const before = await health(o);
  const started = now();
  const times: number[] = [];
  const failed: M0Report["failed"] = [];
  let ok = 0;
  let oversize = 0;
  let next = 0;

  async function worker(): Promise<void> {
    while (next < o.ids.length) {
      const id = o.ids[next++]!;
      const t0 = now();
      try {
        const res = await o.fetcher(`${o.baseUrl}/v1/places/${id}.json`);
        const text = await res.text();
        times.push(now() - t0);
        if (!res.ok) failed.push({ id, reason: `status ${res.status}` });
        else if (new TextEncoder().encode(text).length >= 24_000) {
          oversize++;
          failed.push({ id, reason: "24000 byte limit exceeded" });
        } else if (!o.validate(JSON.parse(text))) failed.push({ id, reason: "fails place-file.v1" });
        else ok++;
      } catch (e) {
        failed.push({ id, reason: e instanceof Error ? e.message : String(e) });
      }
    }
  }
  await Promise.all(Array.from({ length: Math.max(1, o.concurrency) }, worker));

  const durationMs = now() - started;
  const after = await health(o);
  const upstreamCalls: Record<string, number> = {};
  for (const [k, v] of Object.entries(after)) if (v - (before[k] ?? 0) > 0) upstreamCalls[k] = v - (before[k] ?? 0);
  times.sort((a, b) => a - b);
  return { requested: o.ids.length, ok, failed, durationMs, p50Ms: percentile(times, 0.5), p95Ms: percentile(times, 0.95), upstreamCalls, oversize };
}

export interface Projection {
  weatherCallsPerCityPerRefresh: number;
  mau: number;
  monthlyWeatherCalls: number;
  /** Null unless a price per 1000 calls was given: this tool does not guess prices. */
  monthlyEur: number | null;
  withinNfr003: boolean | null;
}

/**
 * Projects monthly weather calls: calls seen per city in this run, times refreshes per day, times 30,
 * times active cities. Assumes one active city per MAU (an upper bound for cost, not a measurement).
 */
export function projectMonthly(report: M0Report, opts: { refreshesPerDay: number; citiesPerUser?: number; pricePer1kCallsEur?: number }): Projection[] {
  const weather = (report.upstreamCalls.open_meteo ?? 0) + (report.upstreamCalls.met_norway ?? 0);
  const perCity = report.requested === 0 ? 0 : weather / report.requested;
  return NFR_003.map(({ mau, maxEurPerMonth }) => {
    const calls = Math.round(perCity * opts.refreshesPerDay * 30 * mau * (opts.citiesPerUser ?? 1));
    const eur = opts.pricePer1kCallsEur === undefined ? null : (calls / 1000) * opts.pricePer1kCallsEur;
    return { weatherCallsPerCityPerRefresh: perCity, mau, monthlyWeatherCalls: calls, monthlyEur: eur, withinNfr003: eur === null ? null : eur <= maxEurPerMonth };
  });
}

/** In-process stand-in for the pipeline: valid place file for any id; health counts one weather call per new city. */
export function mockPipeline(): typeof fetch {
  const built = new Set<string>();
  let weather = 0;
  let holidays = 0;
  return (async (input: RequestInfo | URL) => {
    const url = new URL(typeof input === "string" ? input : input instanceof URL ? input.href : input.url);
    if (url.pathname === "/v1/health") {
      return Response.json({ version: "mock", active_cities_7d: built.size, place_files: built.size, upstream_calls_today: { open_meteo: weather, nager: holidays } });
    }
    const m = /^\/v1\/places\/(\d+)\.json$/.exec(url.pathname);
    if (!m) return new Response("not found", { status: 404 });
    if (!built.has(m[1]!)) {
      built.add(m[1]!);
      weather++;
      holidays++;
    }
    const hourly = Array.from({ length: 48 }, (_, i) => ({ t: new Date(Date.UTC(2026, 11, 6, i)).toISOString().replace(".000Z", "Z"), temp_c: 5, wmo_code: 0, cloud_cover: 0, precip_mm: 0, snowfall_cm: 0 }));
    const sun = [0, 1, 2].map((d) => ({ date: `2026-12-0${6 + d}`, sunrise: `2026-12-0${6 + d}T07:00:00Z`, sunset: `2026-12-0${6 + d}T16:00:00Z`, polar: null }));
    return Response.json({
      v: 1,
      city: { id: m[1], name: "Mock", country: "DE", lat: 48.1, lon: 11.5, tz: "Europe/Berlin" },
      generated_at: "2026-12-06T00:00:00Z",
      source: "open-meteo",
      now: { temp_c: 5, wmo_code: 0, cloud_cover: 0, precip_mm: 0, snowfall_cm: 0, is_day: true, summary_key: "wx.clear.none.day" },
      hourly,
      sun,
      days: [],
      moments: [],
      attribution: ["Weather data by Open-Meteo.com (CC BY 4.0)"],
    });
  }) as typeof fetch;
}

function arg(argv: string[], name: string): string | undefined {
  const i = argv.indexOf(name);
  return i >= 0 ? argv[i + 1] : undefined;
}

export async function main(argv: string[]): Promise<number> {
  const mock = argv.includes("--mock");
  const baseUrl = arg(argv, "--base-url");
  if (!mock && !baseUrl) {
    console.error("m0-run: pass --mock, or --base-url of a deployed staging pipeline (needs a Cloudflare account; T044 is manual).");
    return 2;
  }
  const count = Number(arg(argv, "--cities") ?? DEFAULT_CITY_COUNT);
  const ids = sampleCityIds(loadIndexRows(), count);
  const report = await runM0({
    baseUrl: mock ? "https://mock.invalid" : baseUrl!,
    ids,
    concurrency: Number(arg(argv, "--concurrency") ?? 10),
    fetcher: mock ? mockPipeline() : fetch,
    validate: placeFileValidator(),
  });
  const price = arg(argv, "--price-per-1k-calls-eur");
  const projection = projectMonthly(report, { refreshesPerDay: Number(arg(argv, "--refreshes-per-day") ?? 8), pricePer1kCallsEur: price === undefined ? undefined : Number(price) });
  console.log(JSON.stringify({ mode: mock ? "mock (not a measurement)" : "live", report: { ...report, failed: report.failed.slice(0, 20) }, projection }, null, 2));
  return report.failed.length === 0 ? 0 : 1;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main(process.argv.slice(2)).then((code) => process.exit(code));
}
