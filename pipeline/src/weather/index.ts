import { DEFAULT_MET_USER_AGENT, metUrl, parseMet } from "./met.ts";
import { openMeteoUrl, parseOpenMeteo } from "./open-meteo.ts";
import type { Place, Weather } from "./types.ts";

export { DEFAULT_MET_USER_AGENT, parseMet, parseOpenMeteo };
export type { Place, Weather, WeatherHour, WeatherNow } from "./types.ts";

export class WeatherUnavailableError extends Error {
  constructor(public readonly causes: unknown[]) {
    super("no weather source available");
  }
}

export interface WeatherOptions {
  /** OPEN_METEO_KEY secret; the free endpoint is used when absent. */
  openMeteoKey?: string;
  /** MET_USER_AGENT variable; MET Norway requires an identifying User-Agent. */
  metUserAgent?: string;
  /** Per upstream call. The synchronous build budget is 8 s (spec 7.2). */
  timeoutMs?: number;
}

async function getJson(fetcher: typeof fetch, url: string, init: RequestInit, timeoutMs: number): Promise<unknown> {
  const res = await fetcher(url, { ...init, signal: AbortSignal.timeout(timeoutMs) });
  if (!res.ok) throw new Error(`upstream ${new URL(url).hostname} answered ${res.status}`);
  return res.json();
}

/**
 * One upstream call per build (NFR-004): Open-Meteo first; MET Norway only when Open-Meteo fails
 * (error status, timeout, network error or an unusable body). Never one call per user.
 */
export async function fetchWeather(fetcher: typeof fetch, place: Place, opts: WeatherOptions = {}): Promise<Weather> {
  const timeoutMs = opts.timeoutMs ?? 3500;
  const causes: unknown[] = [];
  try {
    return parseOpenMeteo(await getJson(fetcher, openMeteoUrl(place, opts.openMeteoKey), {}, timeoutMs), place);
  } catch (e) {
    causes.push(e);
  }
  try {
    const headers = { "User-Agent": opts.metUserAgent || DEFAULT_MET_USER_AGENT };
    return parseMet(await getJson(fetcher, metUrl(place), { headers }, timeoutMs), place);
  } catch (e) {
    causes.push(e);
  }
  throw new WeatherUnavailableError(causes);
}
