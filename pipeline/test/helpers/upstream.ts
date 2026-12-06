import { generateKeyPairSync } from "node:crypto";
import { fakeFetch, json, recording } from "./recordings.ts";

const H = 3_600_000;
const D = 86_400_000;
const iso = (ms: number) => new Date(ms).toISOString().slice(0, 16);

export interface WeatherOptions {
  /** Hourly temperature by hour instant (ms). Default 15. */
  temp?: (ms: number) => number;
  /** Hourly snowfall in cm. Default 0. */
  snow?: (ms: number) => number;
  /** Hourly gust in km/h. Default 15. */
  gust?: (ms: number) => number;
}

/** Open-Meteo response in the shape of the live API: yesterday 00:00 GMT plus 6 days, hourly. */
export function openMeteoAt(nowMs: number, o: WeatherOptions = {}) {
  const start = Math.floor(nowMs / D) * D - D;
  const time: string[] = [];
  const cols: Record<string, number[]> = { temperature_2m: [], weather_code: [], cloud_cover: [], precipitation: [], snowfall: [], wind_gusts_10m: [] };
  for (let i = 0; i < 7 * 24; i++) {
    const t = start + i * H;
    time.push(iso(t));
    cols.temperature_2m!.push(o.temp?.(t) ?? 15);
    cols.weather_code!.push(0);
    cols.cloud_cover!.push(20);
    cols.precipitation!.push(0);
    cols.snowfall!.push(o.snow?.(t) ?? 0);
    cols.wind_gusts_10m!.push(o.gust?.(t) ?? 15);
  }
  return {
    current: { time: iso(nowMs), temperature_2m: 15, weather_code: 0, cloud_cover: 20, precipitation: 0, snowfall: 0, wind_gusts_10m: 16, is_day: 1 },
    hourly: { time, ...cols },
  };
}

let account: string | undefined;
/** A throwaway service account with a freshly generated key; never a real credential. */
export function testServiceAccount(): string {
  account ??= JSON.stringify({
    type: "service_account",
    project_id: "meanwhile-test",
    client_email: "push@meanwhile-test.iam.gserviceaccount.com",
    private_key: generateKeyPairSync("rsa", { modulusLength: 2048 }).privateKey.export({ type: "pkcs8", format: "pem" }),
    token_uri: "https://oauth2.googleapis.com/token",
  });
  return account;
}

export interface UpstreamOptions {
  weather?: WeatherOptions;
  /** Days before `nowMs` with snowfall in the archive response. */
  archiveSnowDaysAgo?: number[];
  usgs?: unknown;
  gdacs?: unknown;
  fcmStatus?: () => number;
  /** Make Open-Meteo fail (MET Norway then answers). */
  openMeteoDown?: boolean;
}

/** Every upstream the pipeline talks to, mocked. Anything else throws. FCM sends are collected in `pushes`. */
export function upstreams(nowMs: number, o: UpstreamOptions = {}) {
  const pushes: Array<{ message: { topic: string; data: Record<string, string>; android: { priority: string } } }> = [];
  const f = fakeFetch(async (url, init) => {
    switch (url.hostname) {
      case "api.open-meteo.com":
      case "customer-api.open-meteo.com":
        return o.openMeteoDown ? new Response("down", { status: 503 }) : json(openMeteoAt(nowMs, o.weather));
      case "api.met.no":
        return json(recording("met-norway-muenchen.json"));
      case "archive-api.open-meteo.com": {
        const start = Date.parse(url.searchParams.get("start_date")! + "T00:00:00Z");
        const end = Date.parse(url.searchParams.get("end_date")! + "T00:00:00Z");
        const time: string[] = [];
        const snowfall_sum: number[] = [];
        for (let t = start; t <= end; t += D) {
          time.push(new Date(t).toISOString().slice(0, 10));
          snowfall_sum.push(o.archiveSnowDaysAgo?.includes(Math.floor((nowMs - t) / D)) ? 3 : 0);
        }
        return json({ daily: { time, snowfall_sum } });
      }
      case "date.nager.at": {
        const m = /\/PublicHolidays\/(\d{4})\/DE$/.exec(url.pathname);
        return m ? json(recording(`nager-de-${m[1]}.json`)) : new Response(null, { status: 204 });
      }
      case "earthquake.usgs.gov":
        return json(o.usgs ?? { features: [] });
      case "www.gdacs.org":
        return json(o.gdacs ?? { features: [] });
      case "oauth2.googleapis.com":
        return json({ access_token: "test-token", expires_in: 3600 });
      case "fcm.googleapis.com": {
        const status = o.fcmStatus?.() ?? 200;
        if (status !== 200) return new Response("{}", { status });
        pushes.push(JSON.parse(String(init?.body)));
        return json({ name: "projects/meanwhile-test/messages/1" });
      }
      default:
        throw new Error(`unmocked upstream ${url.hostname}`);
    }
  });
  return { ...f, pushes, hosts: () => f.calls.map((c) => c.url.hostname) };
}
