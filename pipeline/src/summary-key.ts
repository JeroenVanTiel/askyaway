// summary_key: wx.<condition>.<intensity>.<day|night> (docs/strings/README.md). The key is chosen
// here; clients only look it up. Intensity comes from the WMO code (the weather codes already
// distinguish light, moderate and heavy), day/night from is_day. Dry weather with strong gusts reads
// as windy or stormy, at the same thresholds as the sky (docs/sky-model.md, decision 9).
import { STORM_GUST_KMH, WIND_GUST_KMH } from "@askyaway/sky-model";

type Condition = "clear" | "partly_cloudy" | "overcast" | "fog" | "drizzle" | "rain" | "snow" | "thunderstorm" | "windy" | "storm";
type Intensity = "none" | "light" | "moderate" | "heavy";
type Entry = readonly [Condition, Intensity];

const CODES: Record<number, Entry> = {
  0: ["clear", "none"],
  1: ["clear", "none"], // mainly clear
  2: ["partly_cloudy", "none"],
  3: ["overcast", "none"],
  45: ["fog", "none"],
  48: ["fog", "none"], // rime fog
  51: ["drizzle", "light"],
  53: ["drizzle", "moderate"],
  55: ["drizzle", "heavy"],
  56: ["drizzle", "light"], // freezing drizzle
  57: ["drizzle", "heavy"],
  61: ["rain", "light"],
  63: ["rain", "moderate"],
  65: ["rain", "heavy"],
  66: ["rain", "light"], // freezing rain
  67: ["rain", "heavy"],
  71: ["snow", "light"],
  73: ["snow", "moderate"],
  75: ["snow", "heavy"],
  77: ["snow", "light"], // snow grains
  80: ["rain", "light"], // rain showers
  81: ["rain", "moderate"],
  82: ["rain", "heavy"],
  85: ["snow", "light"], // snow showers
  86: ["snow", "heavy"],
  95: ["thunderstorm", "none"],
  96: ["thunderstorm", "none"], // with hail
  99: ["thunderstorm", "none"],
};

/** Codes WMO 4677 defines but Open-Meteo never sends: fall back on the code's family. */
function family(code: number): Entry {
  if (code >= 40 && code <= 49) return ["fog", "none"];
  if (code >= 10 && code <= 19) return ["fog", "none"]; // mist and shallow fog
  if (code >= 50 && code <= 59) return ["drizzle", "moderate"];
  if (code >= 60 && code <= 69) return ["rain", "moderate"];
  if (code >= 70 && code <= 79) return ["snow", "moderate"];
  if (code >= 80 && code <= 84) return ["rain", "moderate"];
  if (code >= 85 && code <= 89) return ["snow", "moderate"];
  if (code >= 90 && code <= 99) return ["thunderstorm", "none"];
  return ["overcast", "none"]; // 4-9 haze and dust, 20-39 recent weather and storms, out of range
}

/** Conditions the wind may take over: no rain, snow, fog or thunder to name instead. */
const DRY: ReadonlySet<Condition> = new Set(["clear", "partly_cloudy", "overcast"]);

/** `gustKmh` is `now.wind_gust_kmh`; missing means calm, as in the sky model. */
export function summaryKey(wmoCode: number, isDay: boolean, gustKmh = 0): string {
  let [condition, intensity] = CODES[wmoCode] ?? family(wmoCode);
  if (DRY.has(condition) && gustKmh >= WIND_GUST_KMH) [condition, intensity] = [gustKmh >= STORM_GUST_KMH ? "storm" : "windy", "none"];
  return `wx.${condition}.${intensity}.${isDay ? "day" : "night"}`;
}
