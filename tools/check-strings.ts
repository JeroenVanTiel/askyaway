import { existsSync, readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const LOCALES = ["en", "nl"] as const;

function load(dir: string, locale: string, errors: string[]): Record<string, unknown> | null {
  const path = join(dir, `${locale}.json`);
  if (!existsSync(path)) {
    errors.push(`${locale}.json is missing in ${dir}`);
    return null;
  }
  try {
    return JSON.parse(readFileSync(path, "utf8")) as Record<string, unknown>;
  } catch (e) {
    errors.push(`${locale}.json: ${(e as Error).message}`);
    return null;
  }
}

/** Returns a list of problems; empty means en.json and nl.json have identical keys. */
export function checkStrings(dir: string): string[] {
  const errors: string[] = [];
  const catalogues = LOCALES.map((l) => [l, load(dir, l, errors)] as const);
  if (catalogues.some(([, c]) => c === null)) return errors;

  for (const [locale, cat] of catalogues) {
    for (const [key, value] of Object.entries(cat!)) {
      if (typeof value !== "string" || value.trim() === "") {
        errors.push(`${locale}.json: key "${key}" has an empty or non-string value`);
      }
    }
  }
  for (const [locale, cat] of catalogues) {
    const other = catalogues.find(([l]) => l !== locale)!;
    for (const key of Object.keys(cat!)) {
      if (!(key in other[1]!)) errors.push(`key "${key}" exists in ${locale}.json but not in ${other[0]}.json`);
    }
  }
  return errors;
}

const isMain = process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
  const dir = join(resolve(dirname(fileURLToPath(import.meta.url)), ".."), "docs", "strings");
  const errors = checkStrings(dir);
  if (errors.length) {
    console.error(errors.map((e) => `FAIL ${e}`).join("\n"));
    process.exit(1);
  }
  console.log("OK: en.json and nl.json have identical keys");
}
