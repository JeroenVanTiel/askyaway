// Copy comes only from docs/strings/<locale>.json (NFR-007). A missing key throws, so a typo
// fails the build instead of shipping a blank label.
import en from "../../../docs/strings/en.json";
import nl from "../../../docs/strings/nl.json";

export const LOCALES = ["en", "nl"] as const;
export type Locale = (typeof LOCALES)[number];
export const DEFAULT_LOCALE: Locale = "en";

const catalogues: Record<Locale, Record<string, string>> = { en, nl };

export function isLocale(value: string | undefined): value is Locale {
  return value !== undefined && (LOCALES as readonly string[]).includes(value);
}

/** Locale for pages without a locale in the URL (the sky card): the browser's first language decides. */
export function pickLocale(languages: readonly string[]): Locale {
  const first = languages[0]?.toLowerCase() ?? "";
  return first === "nl" || first.startsWith("nl-") ? "nl" : DEFAULT_LOCALE;
}

/** Text direction per locale. RTL layout is supported from v1 even though no RTL locale ships. */
export function dirOf(_locale: Locale): "ltr" | "rtl" {
  return "ltr";
}

export function t(locale: Locale, key: string): string {
  const value = catalogues[locale][key];
  if (value === undefined) throw new Error(`missing string "${key}" for locale "${locale}"`);
  return value;
}

/** Replaces every `{name}` placeholder with the matching value. */
export function format(template: string, values: Record<string, string>): string {
  return template.replace(/\{(\w+)\}/g, (whole, name: string) => values[name] ?? whole);
}

/** All strings for one locale, for passing to client scripts that cannot import the catalogue. */
export function catalogue(locale: Locale): Record<string, string> {
  return catalogues[locale];
}
