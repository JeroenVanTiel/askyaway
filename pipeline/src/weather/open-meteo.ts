import { computeOutlook } from "./outlook.ts";
import { HOURLY_COUNT, round, type Place, type Weather, type WeatherHour } from "./types.ts";

/**
 * One request returns the current conditions and three days of hourly data in GMT, so the 48
 * hourly entries always exist even late in the day. The free endpoint is used unless a key is set.
 */
export function openMeteoUrl(place: Place, apiKey?: string): string {
  const host = apiKey ? "customer-api.open-meteo.com" : "api.open-meteo.com";
  const q = new URLSearchParams({
    latitude: String(place.lat),
    longitude: String(place.lon),
    current: "temperature_2m,weather_code,cloud_cover,precipitation,snowfall,wind_gusts_10m,is_day",
    hourly: "temperature_2m,weather_code,cloud_cover,precipitation,snowfall,wind_gusts_10m",
    timezone: "GMT",
    // 6 days ahead and 1 behind: local days up to day 4 stay complete in any zone, and the last 3
    // hours of snowfall are available. One call also feeds the moment rules (NFR-004).
    forecast_days: "6",
    past_days: "1",
    wind_speed_unit: "kmh",
  });
  if (apiKey) q.set("apikey", apiKey);
  return `https://${host}/v1/forecast?${q.toString()}`;
}

type Num = number | null | undefined;
const num = (v: Num, what: string): number => {
  if (typeof v !== "number" || !Number.isFinite(v)) throw new Error(`open-meteo: missing ${what}`);
  return v;
};

// Open-Meteo times with timezone=GMT look like "2026-12-06T00:45".
const toIsoUtc = (t: string): string => `${t.length === 16 ? `${t}:00` : t}Z`;

interface OpenMeteoResponse {
  current?: Record<string, Num | string>;
  hourly?: Record<string, Array<Num | string>>;
}

export function parseOpenMeteo(raw: unknown, place?: Place): Weather {
  const r = raw as OpenMeteoResponse;
  const c = r?.current;
  const h = r?.hourly;
  if (!c || !h || !Array.isArray(h.time)) throw new Error("open-meteo: unexpected response shape");

  const currentMs = Date.parse(toIsoUtc(String(c.time)));
  if (!Number.isFinite(currentMs)) throw new Error("open-meteo: bad current.time");
  const hourMs = Math.floor(currentMs / 3_600_000) * 3_600_000;
  const start = h.time.findIndex((t) => Date.parse(toIsoUtc(String(t))) === hourMs);
  if (start < 0 || h.time.length - start < HOURLY_COUNT) throw new Error("open-meteo: fewer than 48 hourly entries");

  const col = (name: string): Array<Num | string> => {
    const a = h[name];
    if (!Array.isArray(a) || a.length < h.time!.length) throw new Error(`open-meteo: missing hourly.${name}`);
    return a;
  };
  const temp = col("temperature_2m");
  const code = col("weather_code");
  const cloud = col("cloud_cover");
  const precip = col("precipitation");
  const snow = col("snowfall");

  const hourly: WeatherHour[] = [];
  for (let i = start; i < start + HOURLY_COUNT; i++) {
    hourly.push({
      t: toIsoUtc(String(h.time[i])),
      temp_c: num(temp[i] as Num, "temperature_2m"),
      wmo_code: num(code[i] as Num, "weather_code"),
      cloud_cover: Math.round(num(cloud[i] as Num, "cloud_cover")),
      precip_mm: round(num(precip[i] as Num, "precipitation"), 2),
      snowfall_cm: round(num(snow[i] as Num, "snowfall"), 2),
    });
  }

  const currentGust = round(num(c.wind_gusts_10m as Num, "current.wind_gusts_10m"), 1);
  const gustCol = Array.isArray(h.wind_gusts_10m) ? (h.wind_gusts_10m as Array<number | null>) : undefined;
  const outlook = place?.tz
    ? computeOutlook({
        times: h.time.map((t) => Date.parse(toIsoUtc(String(t)))),
        temp: temp.map((v) => (typeof v === "number" ? v : Number.NaN)),
        snow: snow.map((v) => (typeof v === "number" ? v : 0)),
        gust: gustCol,
        nowMs: currentMs,
        currentGustKmh: currentGust,
        tz: place.tz,
      })
    : undefined;

  return {
    source: "open-meteo",
    now: {
      temp_c: num(c.temperature_2m as Num, "current.temperature_2m"),
      wmo_code: num(c.weather_code as Num, "current.weather_code"),
      cloud_cover: Math.round(num(c.cloud_cover as Num, "current.cloud_cover")),
      precip_mm: round(num(c.precipitation as Num, "current.precipitation"), 2),
      snowfall_cm: round(num(c.snowfall as Num, "current.snowfall"), 2),
      wind_gust_kmh: currentGust,
      is_day: num(c.is_day as Num, "current.is_day") === 1,
    },
    hourly,
    ...(outlook ? { outlook } : {}),
  };
}
