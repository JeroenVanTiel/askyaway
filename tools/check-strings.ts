import { existsSync, readdirSync, readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

/** en is the source; every other <locale>.json in the folder is a locale (REQ-LOC-001). */
const SOURCE = "en";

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

/** The locales in a strings folder: en first, then the other <locale>.json files sorted. */
export function localesIn(dir: string): string[] {
  const found = existsSync(dir)
    ? readdirSync(dir).filter((f) => f.endsWith(".json")).map((f) => f.slice(0, -".json".length))
    : [];
  return [SOURCE, ...found.filter((l) => l !== SOURCE).sort()];
}

function placeholders(text: string): string {
  return [...text.matchAll(/\{([^}]*)\}/g)].map((m) => m[1]).sort().join(",");
}

/**
 * Returns a list of problems; empty means every locale file has exactly the keys of en.json, no empty
 * values, and the same {placeholders} per key.
 */
export function checkStrings(dir: string): string[] {
  const errors: string[] = [];
  const locales = localesIn(dir);
  if (locales.length < 2) errors.push(`no locale besides ${SOURCE}.json in ${dir}`);
  const catalogues = locales.map((l) => [l, load(dir, l, errors)] as const);
  if (catalogues.some(([, c]) => c === null)) return errors;
  const source = catalogues[0][1]!;

  for (const [locale, cat] of catalogues) {
    for (const [key, value] of Object.entries(cat!)) {
      if (typeof value !== "string" || value.trim() === "") {
        errors.push(`${locale}.json: key "${key}" has an empty or non-string value`);
      } else if (typeof source[key] === "string" && placeholders(value) !== placeholders(source[key] as string)) {
        errors.push(`${locale}.json: key "${key}" has placeholders {${placeholders(value)}} instead of {${placeholders(source[key] as string)}}`);
      }
    }
  }
  for (const [locale, cat] of catalogues.slice(1)) {
    for (const key of Object.keys(source)) {
      if (!(key in cat!)) errors.push(`key "${key}" exists in ${SOURCE}.json but not in ${locale}.json`);
    }
    for (const key of Object.keys(cat!)) {
      if (!(key in source)) errors.push(`key "${key}" exists in ${locale}.json but not in ${SOURCE}.json`);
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
  console.log(`OK: ${localesIn(dir).join(", ")} have identical keys and placeholders`);
}
