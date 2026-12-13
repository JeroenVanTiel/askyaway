// Generates the Android string resources from docs/strings (the owner-approved catalogues), so the
// Android app never holds copy of its own (NFR-007). One resource per key: "onb.title" becomes
// R.string.onb__title. Placeholders stay as {name}; the app fills them by name, like iOS and web.
//
//   npx tsx tools/gen-android-strings.ts          write the files
//   npx tsx tools/gen-android-strings.ts --check  fail when the files differ (CI)
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { localesIn } from "./check-strings.ts";

const repoRoot = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const SOURCE = "en";

/** Android resource name for a catalogue key: dots become double underscores (keys never contain "__"). */
export function resourceName(key: string): string {
  if (key.includes("__")) throw new Error(`key "${key}" contains "__"`);
  if (!/^[a-z0-9_.]+$/.test(key)) throw new Error(`key "${key}" is not lower-case a-z, 0-9, _ and .`);
  return key.replaceAll(".", "__");
}

/** Escapes text for an Android <string>: XML first, then Android's own escapes. */
export function escapeAndroid(text: string): string {
  let s = text.replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;");
  s = s.replaceAll("\\", "\\\\").replaceAll("'", "\\'").replaceAll('"', '\\"').replaceAll("\n", "\\n");
  if (s.startsWith("@") || s.startsWith("?")) s = `\\${s}`;
  return s;
}

/** values (en) or values-<locale>; Android uses "-r" for regions (pt-BR becomes values-pt-rBR). */
export function valuesDir(locale: string): string {
  if (locale === SOURCE) return "values";
  const [lang, region] = locale.split(/[-_]/);
  return region ? `values-${lang}-r${region.toUpperCase()}` : `values-${lang}`;
}

export function stringsXml(catalogue: Record<string, string>): string {
  const lines = Object.entries(catalogue).map(
    ([key, text]) => `    <string name="${resourceName(key)}">${escapeAndroid(text)}</string>`,
  );
  return [
    '<?xml version="1.0" encoding="utf-8"?>',
    "<!-- Generated from docs/strings by tools/gen-android-strings.ts. Do not edit. -->",
    "<resources>",
    ...lines,
    "</resources>",
    "",
  ].join("\n");
}

export function keysKotlin(keys: string[]): string {
  const entries = keys.map((k) => `    "${k}" to R.string.${resourceName(k)},`);
  return [
    "// Generated from docs/strings by tools/gen-android-strings.ts. Do not edit.",
    "package app.askyaway.android",
    "",
    "/** Catalogue key (docs/strings) to its string resource. */",
    "internal val catalogueIds: Map<String, Int> = mapOf(",
    ...entries,
    ")",
    "",
  ].join("\n");
}

/** Every generated file: path relative to the repository root, and its contents. */
export function generate(root: string): Map<string, string> {
  const dir = join(root, "docs", "strings");
  const files = new Map<string, string>();
  let sourceKeys: string[] = [];
  for (const locale of localesIn(dir)) {
    const catalogue = JSON.parse(readFileSync(join(dir, `${locale}.json`), "utf8")) as Record<string, string>;
    if (locale === SOURCE) sourceKeys = Object.keys(catalogue);
    files.set(`android/app/src/main/res/${valuesDir(locale)}/catalogue.xml`, stringsXml(catalogue));
  }
  files.set("android/app/src/main/kotlin/app/askyaway/android/CatalogueIds.kt", keysKotlin(sourceKeys));
  return files;
}

const isMain = process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
  const check = process.argv.includes("--check");
  const stale: string[] = [];
  for (const [rel, text] of generate(repoRoot)) {
    const path = join(repoRoot, rel);
    if (check) {
      if (!existsSync(path) || readFileSync(path, "utf8") !== text) stale.push(rel);
    } else {
      mkdirSync(dirname(path), { recursive: true });
      writeFileSync(path, text);
    }
  }
  if (stale.length) {
    console.error(`FAIL out of date (run npx tsx tools/gen-android-strings.ts):\n${stale.join("\n")}`);
    process.exit(1);
  }
  console.log(check ? "OK: Android strings match docs/strings" : "Wrote the Android strings");
}
