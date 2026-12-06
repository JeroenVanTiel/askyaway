export type EasterKind = "western" | "orthodox";

/** Days since 1970-01-01 (UTC) for a calendar date. */
export function toDayNumber(year: number, month: number, day: number): number {
  return Math.round(Date.UTC(year, month - 1, day) / 86_400_000);
}

export function fromDayNumber(n: number): string {
  const d = new Date(n * 86_400_000);
  const y = String(d.getUTCFullYear()).padStart(4, "0");
  const m = String(d.getUTCMonth() + 1).padStart(2, "0");
  const dd = String(d.getUTCDate()).padStart(2, "0");
  return `${y}-${m}-${dd}`;
}

/** Western Easter Sunday as a Gregorian day number (Anonymous Gregorian algorithm). */
function westernEaster(year: number): number {
  const a = year % 19;
  const b = Math.floor(year / 100);
  const c = year % 100;
  const d = Math.floor(b / 4);
  const e = b % 4;
  const f = Math.floor((b + 8) / 25);
  const g = Math.floor((b - f + 1) / 3);
  const h = (19 * a + b - d - g + 15) % 30;
  const i = Math.floor(c / 4);
  const k = c % 4;
  const l = (32 + 2 * e + 2 * i - h - k) % 7;
  const m = Math.floor((a + 11 * h + 22 * l) / 451);
  const month = Math.floor((h + l - 7 * m + 114) / 31);
  const day = ((h + l - 7 * m + 114) % 31) + 1;
  return toDayNumber(year, month, day);
}

/** Orthodox Easter Sunday as a Gregorian day number (Julian computus, then Julian -> Gregorian). */
function orthodoxEaster(year: number): number {
  const a = year % 4;
  const b = year % 7;
  const c = year % 19;
  const d = (19 * c + 15) % 30;
  const e = (2 * a + 4 * b - d + 34) % 7;
  const month = Math.floor((d + e + 114) / 31);
  const day = ((d + e + 114) % 31) + 1;
  // The Julian calendar date (month/day) is read as a day count and shifted by the
  // Julian-Gregorian gap, which is floor(y/100) - floor(y/400) - 2 days (13 for 1900-2099).
  const gap = Math.floor(year / 100) - Math.floor(year / 400) - 2;
  return toDayNumber(year, month, day) + gap;
}

export function easterDayNumber(year: number, kind: EasterKind): number {
  return kind === "western" ? westernEaster(year) : orthodoxEaster(year);
}

/** Easter Sunday as a Gregorian "YYYY-MM-DD" string. */
export function easterDate(year: number, kind: EasterKind): string {
  return fromDayNumber(easterDayNumber(year, kind));
}
