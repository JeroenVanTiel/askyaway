// Estimates whether app text fits on one line, per slot in docs/qa/single-line.v1.json, for every
// locale. Measures with Inter in Chromium (Inter runs a little wider than SF Pro, so this errs on the
// safe side); the exact check is ios/SkyAwayTests/SingleLineTextTests.swift on a Mac.
// Usage: npx tsx tools/check-single-line.ts            (report)
//        npx tsx tools/check-single-line.ts --strict   (exit 1 when anything is over)
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { chromium } from "playwright";

interface Reserve { keys?: string[]; literals?: string[]; size: number; weight: number; extra: number }
interface Slot {
  id: string; where: string; keys?: string[]; exclude?: string[]; literals?: Record<string, string[]>;
  join?: boolean; upper?: boolean; size: number; weight: number; width: number; reserve?: Reserve; scale?: number;
}
interface Manifest { args: Record<string, Record<string, string>>; slots: Slot[] }

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const manifest = JSON.parse(readFileSync(join(root, "docs/qa/single-line.v1.json"), "utf8")) as Manifest;
const LOCALES = Object.keys(manifest.args);
const catalogue = Object.fromEntries(LOCALES.map((l) => [l, JSON.parse(readFileSync(join(root, `docs/strings/${l}.json`), "utf8"))])) as Record<string, Record<string, string>>;

/** Keys of a slot in catalogue order; a trailing or inner `*` matches any run of characters. */
export function expandKeys(patterns: string[], exclude: string[], all: string[]): string[] {
  const res = patterns.map((p) => new RegExp("^" + p.split("*").map((s) => s.replace(/[.]/g, "\\.")).join(".*") + "$"));
  return all.filter((k) => res.some((r) => r.test(k)) && !exclude.includes(k));
}

const fill = (text: string, args: Record<string, string>) => text.replace(/\{(\w+)\}/g, (m, k: string) => args[k] ?? m);

interface Row { slot: string; locale: string; key: string; text: string; width: number; room: number; scale: number }

async function main() {
  const browser = await chromium.launch();
  const page = await browser.newPage();
  await page.setContent("<canvas></canvas>");
  const measure = (texts: Array<[string, number, number]>) =>
    page.evaluate((items) => {
      const ctx = document.querySelector("canvas")!.getContext("2d")!;
      return items.map(([t, size, weight]) => { ctx.font = `${weight} ${size}px Inter`; return ctx.measureText(t).width; });
    }, texts);

  const rows: Row[] = [];
  for (const slot of manifest.slots) {
    for (const locale of LOCALES) {
      const cat = catalogue[locale]!, args = manifest.args[locale]!;
      const keys = slot.keys ? expandKeys(slot.keys, slot.exclude ?? [], Object.keys(cat)) : [];
      let items: Array<[string, string]> = slot.literals ? (slot.literals[locale] ?? []).map((t) => ["(value)", t]) : keys.map((k) => [k, fill(cat[k]!, args)]);
      if (slot.join) items = [[keys.join(" + "), items.map(([, t]) => t).join(" ")]];
      if (slot.upper) items = items.map(([k, t]) => [k, t.toLocaleUpperCase(locale)]);
      let room = slot.width;
      if (slot.reserve) {
        const r = slot.reserve;
        const texts = r.literals ?? expandKeys(r.keys ?? [], [], Object.keys(cat)).map((k) => fill(cat[k]!, args));
        room -= Math.max(...(await measure(texts.map((t) => [t, r.size, r.weight])))) + r.extra;
      }
      const widths = await measure(items.map(([, t]) => [t, slot.size, slot.weight]));
      items.forEach(([key, text], i) => rows.push({ slot: slot.id, locale, key, text, width: widths[i]!, room, scale: slot.scale ?? 1 }));
    }
  }
  await browser.close();

  const over = rows.filter((r) => r.width > r.room / r.scale);
  const shrinks = rows.filter((r) => r.width > r.room && r.width <= r.room / r.scale);
  const tight = rows.filter((r) => r.width <= r.room && r.width > r.room * 0.93);
  const line = (r: Row) => `  ${r.slot.padEnd(28)} ${r.locale}  ${Math.round(r.width).toString().padStart(4)} / ${Math.round(r.room).toString().padEnd(4)} ${r.width > r.room ? `${Math.round((r.room / r.width) * 100)}%`.padEnd(5) : "     "}${r.key.padEnd(30)} "${r.text}"`;
  console.log(`Checked ${rows.length} texts in ${manifest.slots.length} slots (${LOCALES.join(", ")}), Inter estimate.`);
  console.log(`\nOVER (wraps or truncates, even shrunk): ${over.length}`);
  over.forEach((r) => console.log(line(r)));
  console.log(`\nSHRINKS (fits on one line, shrunk to the % shown): ${shrinks.length}`);
  shrinks.forEach((r) => console.log(line(r)));
  console.log(`\nTIGHT (93-100% of the room, check on device): ${tight.length}`);
  tight.forEach((r) => console.log(line(r)));
  if (process.argv.includes("--strict") && over.length) process.exit(1);
}

const isMain = process.argv[1] && fileURLToPath(import.meta.url) === join(process.argv[1]);
if (isMain) await main();
