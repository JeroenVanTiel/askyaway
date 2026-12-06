import { easterDayNumber, fromDayNumber, toDayNumber } from "./easter.ts";

export type Rule =
  | { fixed: string }
  | { month: number; weekday: number; nth: number }
  | { easter: "western" | "orthodox"; offset_days: number };

export interface ImportantDaysRule {
  key: string;
  countries: string[];
  rule: Rule;
  source_url?: string;
}

export interface ImportantDaysTable {
  v: 1;
  rules: ImportantDaysRule[];
}

/** Shape of a place-file `days` item (schemas/place-file.v1.schema.json). */
export interface DayItem {
  date: string;
  kind: "important_day";
  name_key: string;
  name_en?: string;
}

/** ISO weekday of a day number: 1 = Monday ... 7 = Sunday. 1970-01-01 was a Thursday (4). */
function isoWeekday(dayNumber: number): number {
  return ((((dayNumber + 3) % 7) + 7) % 7) + 1;
}

function daysInMonth(year: number, month: number): number {
  return toDayNumber(month === 12 ? year + 1 : year, month === 12 ? 1 : month + 1, 1) -
    toDayNumber(year, month, 1);
}

/** nth (1-5) or last (-1) occurrence of an ISO weekday in a month; undefined if it does not exist. */
function nthWeekday(year: number, month: number, weekday: number, nth: number): number | undefined {
  if (nth === -1) {
    const last = toDayNumber(year, month, daysInMonth(year, month));
    return last - ((isoWeekday(last) - weekday + 7) % 7);
  }
  const first = toDayNumber(year, month, 1);
  const day = first + ((weekday - isoWeekday(first) + 7) % 7) + (nth - 1) * 7;
  return day < first + daysInMonth(year, month) ? day : undefined;
}

/**
 * FR special case. The important-days.v1 schema has no field for exceptions, so it is an
 * evaluator rule keyed on key=mothers_day + country=FR: Mother's Day is the last Sunday of May,
 * except when that Sunday is Pentecost (western Easter + 49), when it moves to the first Sunday
 * of June.
 */
function isFrenchMothersDay(r: ImportantDaysRule, country: string): boolean {
  return country === "FR" && r.key === "mothers_day";
}

function evaluate(r: ImportantDaysRule, country: string, year: number): number | undefined {
  const rule = r.rule;
  if ("fixed" in rule) {
    const month = Number(rule.fixed.slice(0, 2));
    const day = Number(rule.fixed.slice(3, 5));
    return toDayNumber(year, month, day);
  }
  if ("easter" in rule) return easterDayNumber(year, rule.easter) + rule.offset_days;
  const day = nthWeekday(year, rule.month, rule.weekday, rule.nth);
  if (day !== undefined && isFrenchMothersDay(r, country) && day === easterDayNumber(year, "western") + 49) {
    return nthWeekday(year, 6, 7, 1);
  }
  return day;
}

/**
 * Important days for a country between two dates (inclusive, "YYYY-MM-DD"), sorted by date,
 * shaped like place-file `days` items.
 */
export function daysInRange(
  table: ImportantDaysTable,
  country: string,
  fromDate: string,
  toDate: string,
): DayItem[] {
  const from = toDayNumber(Number(fromDate.slice(0, 4)), Number(fromDate.slice(5, 7)), Number(fromDate.slice(8, 10)));
  const to = toDayNumber(Number(toDate.slice(0, 4)), Number(toDate.slice(5, 7)), Number(toDate.slice(8, 10)));
  const out: DayItem[] = [];
  if (to < from) return out;
  const firstYear = Number(fromDate.slice(0, 4));
  const lastYear = Number(toDate.slice(0, 4));
  for (const r of table.rules) {
    if (!r.countries.includes(country)) continue;
    for (let year = firstYear; year <= lastYear; year++) {
      const day = evaluate(r, country, year);
      if (day !== undefined && day >= from && day <= to) {
        out.push({ date: fromDayNumber(day), kind: "important_day", name_key: `day.${r.key}` });
      }
    }
  }
  return out.sort((a, b) => a.date.localeCompare(b.date) || a.name_key.localeCompare(b.name_key));
}
