// Generates the three hand-checked sample place files in /fixtures/place-files.
// Weather is a deterministic, plausible late-November pattern per city (not real observations);
// sunrise/sunset use the NOAA general solar position equations (zenith 90.833 deg).
// Usage: npx tsx tools/gen-place-files.ts
import { mkdirSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const GENERATED_AT = "2026-11-29T15:00:00Z";
const HOURS = 48;

interface Hour {
  wmo: number;
  cloud: number;
  precip: number;
  snow?: number;
}

interface CityDef {
  file: string;
  city: { id: string; name: string; country: string; admin1: string; lat: number; lon: number; tz: string };
  utcOffsetHours: number;
  tempBase: number;
  tempAmp: number;
  /** Weather for hour index i (0 = generated_at hour) at local hour h. */
  weather: (i: number, h: number) => Hour;
  summaryKey: string;
  days: object[];
  moments: object[];
}

const noise = (i: number, salt: number) => {
  const x = Math.sin(i * 12.9898 + salt * 78.233) * 43758.5453;
  return x - Math.floor(x); // 0..1, deterministic
};
const r1 = (n: number) => Math.round(n * 10) / 10;

function sunTimes(dateIso: string, lat: number, lon: number) {
  const [y, m, d] = dateIso.split("-").map(Number) as [number, number, number];
  const doy = Math.round((Date.UTC(y, m - 1, d) - Date.UTC(y, 0, 0)) / 86400000);
  const g = ((2 * Math.PI) / 365) * (doy - 1);
  const eqtime =
    229.18 *
    (0.000075 + 0.001868 * Math.cos(g) - 0.032077 * Math.sin(g) - 0.014615 * Math.cos(2 * g) - 0.040849 * Math.sin(2 * g));
  const decl =
    0.006918 - 0.399912 * Math.cos(g) + 0.070257 * Math.sin(g) - 0.006758 * Math.cos(2 * g) +
    0.000907 * Math.sin(2 * g) - 0.002697 * Math.cos(3 * g) + 0.00148 * Math.sin(3 * g);
  const latR = (lat * Math.PI) / 180;
  const cosH = Math.cos((90.833 * Math.PI) / 180) / (Math.cos(latR) * Math.cos(decl)) - Math.tan(latR) * Math.tan(decl);
  if (cosH > 1) return { date: dateIso, sunrise: null, sunset: null, polar: "night" };
  if (cosH < -1) return { date: dateIso, sunrise: null, sunset: null, polar: "day" };
  const ha = (Math.acos(cosH) * 180) / Math.PI;
  const iso = (minutes: number) => new Date(Date.UTC(y, m - 1, d) + Math.round(minutes) * 60000).toISOString().replace(".000Z", "Z");
  return {
    date: dateIso,
    sunrise: iso(720 - 4 * (lon + ha) - eqtime),
    sunset: iso(720 - 4 * (lon - ha) - eqtime),
    polar: null,
  };
}

const cities: CityDef[] = [
  {
    file: "cebu.json",
    city: { id: "1717512", name: "Cebu City", country: "PH", admin1: "Central Visayas", lat: 10.3157, lon: 123.8854, tz: "Asia/Manila" },
    utcOffsetHours: 8,
    tempBase: 27.4,
    tempAmp: 3.2,
    summaryKey: "wx.partly_cloudy.none.night",
    weather: (i, h) => {
      // Night: mostly cloudy. Morning shower 05-08. Fair midday, afternoon showers 14-16. Evening cloudy.
      if (h >= 5 && h <= 7) return { wmo: 80, cloud: 90 + Math.round(noise(i, 1) * 8), precip: r1(0.4 + noise(i, 2) * 1.4) };
      if (h >= 14 && h <= 16) return { wmo: 80, cloud: 88 + Math.round(noise(i, 3) * 10), precip: r1(1.2 + noise(i, 4) * 2.6) };
      if (h === 17 || h === 18) return { wmo: 3, cloud: 82 + Math.round(noise(i, 5) * 12), precip: r1(noise(i, 6) * 0.2) };
      if (h >= 9 && h <= 13) return { wmo: 2, cloud: 40 + Math.round(noise(i, 7) * 25), precip: 0 };
      if (h >= 19 || h <= 2) return { wmo: i === 0 ? 2 : 3, cloud: i === 0 ? 55 : 70 + Math.round(noise(i, 8) * 20), precip: 0 };
      return { wmo: 3, cloud: 75 + Math.round(noise(i, 9) * 15), precip: 0 };
    },
    days: [
      { date: "2026-11-30", kind: "public_holiday", name_key: "day.bonifacio_day", name_local: "Araw ni Bonifacio", name_en: "Bonifacio Day" },
      { date: "2026-12-08", kind: "public_holiday", name_key: "day.immaculate_conception", name_local: "Kapistahan ng Immaculada Concepcion", name_en: "Feast of the Immaculate Conception" },
      { date: "2026-12-25", kind: "public_holiday", name_key: "day.christmas_day", name_local: "Araw ng Pasko", name_en: "Christmas Day" },
      { date: "2026-12-30", kind: "public_holiday", name_key: "day.rizal_day", name_local: "Araw ni Rizal", name_en: "Rizal Day" },
      { date: "2027-01-01", kind: "public_holiday", name_key: "day.new_years_day", name_local: "Bagong Taon", name_en: "New Year's Day" },
    ],
    moments: [],
  },
  {
    file: "krakow.json",
    city: { id: "3094802", name: "Kraków", country: "PL", admin1: "Lesser Poland", lat: 50.0614, lon: 19.9366, tz: "Europe/Warsaw" },
    utcOffsetHours: 1,
    tempBase: -2.4,
    tempAmp: 1.8,
    summaryKey: "wx.snow.light.night",
    weather: (i, h) => {
      // Light snow from 15:00 local on the 29th, moderate around 19-21, easing overnight,
      // grey and dry through the morning, flurries again from midday on 1 December.
      if (i <= 3) return { wmo: 71, cloud: 100, precip: r1(0.2 + noise(i, 1) * 0.2), snow: r1(0.3 + noise(i, 2) * 0.3) };
      if (i >= 4 && i <= 6) return { wmo: 73, cloud: 100, precip: r1(0.5 + noise(i, 3) * 0.3), snow: r1(0.8 + noise(i, 4) * 0.5) };
      if (i >= 7 && i <= 11) return { wmo: 71, cloud: 100, precip: r1(0.1 + noise(i, 5) * 0.2), snow: r1(0.2 + noise(i, 6) * 0.3) };
      if (i >= 31 && i <= 38) return { wmo: 71, cloud: 95 + Math.round(noise(i, 7) * 5), precip: r1(0.1 + noise(i, 8) * 0.2), snow: r1(0.2 + noise(i, 9) * 0.3) };
      if (h >= 5 && h <= 9) return { wmo: 45, cloud: 100, precip: 0 };
      return { wmo: 3, cloud: 88 + Math.round(noise(i, 10) * 12), precip: 0 };
    },
    days: [
      { date: "2026-12-06", kind: "important_day", name_key: "day.saint_nicholas", name_local: "Mikołajki", name_en: "St. Nicholas Day" },
      { date: "2026-12-24", kind: "public_holiday", name_key: "day.christmas_eve", name_local: "Wigilia Bożego Narodzenia", name_en: "Christmas Eve" },
      { date: "2026-12-25", kind: "public_holiday", name_key: "day.christmas_day", name_local: "Boże Narodzenie", name_en: "Christmas Day" },
      { date: "2026-12-26", kind: "public_holiday", name_key: "day.second_christmas_day", name_local: "Drugi dzień Bożego Narodzenia", name_en: "Second Day of Christmas" },
      { date: "2027-01-01", kind: "public_holiday", name_key: "day.new_years_day", name_local: "Nowy Rok", name_en: "New Year's Day" },
      { date: "2027-01-06", kind: "public_holiday", name_key: "day.epiphany", name_local: "Trzech Króli", name_en: "Epiphany" },
    ],
    moments: [
      { id: "first_snow-3094802-20261129", type: "first_snow", severity: "normal", at: "2026-11-29T14:00:00Z", data: { snowfall_cm: 0.4 } },
    ],
  },
  {
    file: "tromso-polar-night.json",
    city: { id: "3137469", name: "Tromsø", country: "NO", admin1: "Troms", lat: 69.6496, lon: 18.957, tz: "Europe/Oslo" },
    utcOffsetHours: 1,
    tempBase: -3.4,
    tempAmp: 1.2,
    summaryKey: "wx.overcast.none.night",
    weather: (i, h) => {
      // Overcast with snow showers late evening, clearing to a cold, starry stretch before dawn.
      if (i >= 5 && i <= 9) return { wmo: 85, cloud: 92 + Math.round(noise(i, 1) * 8), precip: r1(0.1 + noise(i, 2) * 0.2), snow: r1(0.3 + noise(i, 3) * 0.5) };
      if (i >= 12 && i <= 20) return { wmo: i % 3 === 0 ? 1 : 0, cloud: 5 + Math.round(noise(i, 4) * 25), precip: 0 };
      if (i >= 30 && i <= 34) return { wmo: 71, cloud: 100, precip: r1(0.2 + noise(i, 5) * 0.2), snow: r1(0.3 + noise(i, 6) * 0.4) };
      return { wmo: 3, cloud: 85 + Math.round(noise(i, 7) * 15), precip: 0 };
    },
    days: [
      { date: "2026-12-24", kind: "important_day", name_key: "day.christmas_eve", name_local: "Julaften", name_en: "Christmas Eve" },
      { date: "2026-12-25", kind: "public_holiday", name_key: "day.christmas_day", name_local: "Første juledag", name_en: "Christmas Day" },
      { date: "2026-12-26", kind: "public_holiday", name_key: "day.second_christmas_day", name_local: "Andre juledag", name_en: "Second Day of Christmas" },
      { date: "2027-01-01", kind: "public_holiday", name_key: "day.new_years_day", name_local: "Første nyttårsdag", name_en: "New Year's Day" },
    ],
    moments: [],
  },
];

function build(def: CityDef) {
  const start = Date.parse(GENERATED_AT);
  const hourly = Array.from({ length: HOURS }, (_, i) => {
    const t = new Date(start + i * 3600000);
    const h = (t.getUTCHours() + def.utcOffsetHours + 24) % 24;
    const w = def.weather(i, h);
    // Diurnal curve: coldest ~05:00 local, warmest ~14:00 local.
    const diurnal = Math.cos(((h - 14) / 24) * 2 * Math.PI);
    const temp = r1(def.tempBase + def.tempAmp * diurnal + (noise(i, 11) - 0.5) * 0.6);
    const entry: Record<string, number | string> = {
      t: t.toISOString().replace(".000Z", "Z"),
      temp_c: temp,
      wmo_code: w.wmo,
      cloud_cover: Math.min(100, w.cloud),
      precip_mm: w.precip,
    };
    if (w.snow !== undefined) entry.snowfall_cm = w.snow;
    return entry;
  });

  const first = hourly[0]!;
  const w0 = def.weather(0, (new Date(start).getUTCHours() + def.utcOffsetHours + 24) % 24);
  const localStart = new Date(start + def.utcOffsetHours * 3600000);
  const sun = [0, 1, 2].map((n) => {
    const d = new Date(Date.UTC(localStart.getUTCFullYear(), localStart.getUTCMonth(), localStart.getUTCDate() + n));
    return sunTimes(d.toISOString().slice(0, 10), def.city.lat, def.city.lon);
  });

  const now: Record<string, unknown> = {
    temp_c: first.temp_c,
    wmo_code: first.wmo_code,
    cloud_cover: first.cloud_cover,
    precip_mm: first.precip_mm,
  };
  if (w0.snow !== undefined) now.snowfall_cm = w0.snow;
  now.wind_gust_kmh = def.city.country === "NO" ? 29 : def.city.country === "PH" ? 24 : 18;
  now.is_day = false; // 16:00-23:00 local at generated_at: after sunset (or polar night) in all three
  now.summary_key = def.summaryKey;

  return {
    v: 1,
    city: def.city,
    generated_at: GENERATED_AT,
    source: "open-meteo",
    now,
    hourly,
    sun,
    days: def.days,
    moments: def.moments,
    attribution: ["Weather data by Open-Meteo.com (CC BY 4.0)"],
  };
}

const outDir = join(resolve(dirname(fileURLToPath(import.meta.url)), ".."), "fixtures", "place-files");
mkdirSync(outDir, { recursive: true });
for (const def of cities) {
  const json = JSON.stringify(build(def), null, 1) + "\n";
  writeFileSync(join(outDir, def.file), json);
  console.log(`${def.file}: ${Buffer.byteLength(json)} bytes`);
}
