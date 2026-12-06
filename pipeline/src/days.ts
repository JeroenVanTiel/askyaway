import { daysInRange, type ImportantDaysTable } from "@meanwhile/important-days";
import type { KVNamespace } from "@cloudflare/workers-types";
import importantDaysTable from "../../data/important-days.v1.json";
import { isoSubdivision } from "./admin1-iso.ts";

export const WINDOW_DAYS = 60;
const HOLIDAY_TTL_SECONDS = 30 * 24 * 3600;
const NAGER_TIMEOUT_MS = 3000;

export interface DaysCity {
  country: string;
  admin1?: string;
  tz: string;
}

/** A place-file `days` item (schemas/place-file.v1.schema.json). */
export interface PlaceDay {
  date: string;
  kind: "public_holiday" | "important_day";
  name_key: string;
  name_local?: string;
  name_en?: string;
}

export interface DaysDeps {
  fetcher: typeof fetch;
  /** Holiday responses are cached here as `hol:<CC>:<year>`. */
  kv: Pick<KVNamespace, "get" | "put">;
  table?: ImportantDaysTable;
}

interface NagerHoliday {
  date: string;
  localName: string;
  name: string;
  counties: string[] | null;
  types: string[];
}

/** Local calendar date (YYYY-MM-DD) of an instant in an IANA time zone. */
export function localDate(ms: number, tz: string): string {
  return new Intl.DateTimeFormat("en-CA", { timeZone: tz, year: "numeric", month: "2-digit", day: "2-digit" }).format(ms);
}

export function addDays(isoDate: string, n: number): string {
  const [y, m, d] = isoDate.split("-").map(Number) as [number, number, number];
  return new Date(Date.UTC(y, m - 1, d + n)).toISOString().slice(0, 10);
}

/** Names that already have a catalogue key under a different English spelling. */
const KEY_ALIASES: Record<string, string> = { second_day_of_christmas: "second_christmas_day" };

/** day.<slug of the English name>; clients fall back to name_local / name_en for keys they lack. */
function nameKey(nameEn: string): string {
  const slug = nameEn.toLowerCase().replace(/['’]/g, "").replace(/[^a-z0-9]+/g, "_").replace(/^_+|_+$/g, "");
  return `day.${KEY_ALIASES[slug] ?? slug}`;
}

async function holidaysFor(deps: DaysDeps, country: string, year: number): Promise<NagerHoliday[]> {
  const key = `hol:${country}:${year}`;
  const cached = await deps.kv.get(key);
  if (cached) return JSON.parse(cached) as NagerHoliday[];

  const res = await deps.fetcher(`https://date.nager.at/api/v3/PublicHolidays/${year}/${country}`, {
    signal: AbortSignal.timeout(NAGER_TIMEOUT_MS),
  });
  if (!res.ok) throw new Error(`nager.date answered ${res.status}`);
  // 204 (country not covered) has no body.
  const list = res.status === 204 ? [] : ((await res.json()) as NagerHoliday[]);
  const slim = list.map(({ date, localName, name, counties, types }) => ({ date, localName, name, counties, types }));
  await deps.kv.put(key, JSON.stringify(slim), { expirationTtl: HOLIDAY_TTL_SECONDS });
  return slim;
}

const kindOrder = { public_holiday: 0, important_day: 1 } as const;

/**
 * Holidays and important days for the next 60 local days, sorted. A Nager.Date outage drops the
 * public holidays (and is not cached) but never fails the build.
 */
export async function buildDays(deps: DaysDeps, city: DaysCity, nowMs: number): Promise<PlaceDay[]> {
  const from = localDate(nowMs, city.tz);
  const to = addDays(from, WINDOW_DAYS - 1);
  const subdivision = isoSubdivision(city.country, city.admin1);

  const items = new Map<string, PlaceDay>();
  for (let year = Number(from.slice(0, 4)); year <= Number(to.slice(0, 4)); year++) {
    let list: NagerHoliday[];
    try {
      list = await holidaysFor(deps, city.country, year);
    } catch {
      continue;
    }
    for (const h of list) {
      if (h.date < from || h.date > to || !h.types?.includes("Public")) continue;
      const regional = h.counties && h.counties.length > 0;
      if (regional && !(subdivision && h.counties!.includes(subdivision))) continue;
      const day: PlaceDay = {
        date: h.date,
        kind: "public_holiday",
        name_key: nameKey(h.name),
        name_local: h.localName,
        name_en: h.name,
      };
      items.set(`${day.date} ${day.name_key}`, day);
    }
  }

  const table = deps.table ?? (importantDaysTable as unknown as ImportantDaysTable);
  for (const d of daysInRange(table, city.country, from, to)) {
    const k = `${d.date} ${d.name_key}`;
    if (!items.has(k)) items.set(k, { ...d });
  }

  return [...items.values()].sort(
    (a, b) => a.date.localeCompare(b.date) || kindOrder[a.kind] - kindOrder[b.kind] || a.name_key.localeCompare(b.name_key),
  );
}
