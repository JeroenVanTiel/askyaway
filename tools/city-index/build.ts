// Builds data/city-index.v1.json(.gz) from GeoNames cities1000 (CC BY 4.0). See README.md.
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, statSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { gzipSync, inflateRawSync } from "node:zlib";
import Ajv2020 from "ajv/dist/2020.js";
import addFormats from "ajv-formats";
import { fold } from "../../packages/city-search/src/fold.ts";

const here = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(here, "..", "..");
const BASE_URL = "https://download.geonames.org/export/dump/";

export type CityRow = [number, string, string, string, number | null, number, number, number, number];
export interface CityIndex {
  v: 1;
  generated_at: string;
  attribution: "GeoNames (CC BY 4.0)";
  tz: string[];
  admin1: string[];
  cities: CityRow[];
}

/** Max alternate names kept per city, by population tier (largest tier first). */
const ALTERNATE_CAPS: Array<[minPopulation: number, cap: number]> = [
  [1_000_000, 60],
  [100_000, 25],
  [15_000, 10],
  [5_000, 5],
  [0, 3],
];

/**
 * Alternate-name heuristic. cities1000 gives alternate names without language tags, so we cannot
 * select by language. We keep names that are plain Latin script once folded (this covers en, nl, de
 * and the Latin-script native names), and bound the count by city size, because exonyms matter for
 * large cities. Returns folded names, without the display name itself.
 */
export function selectAlternates(name: string, asciiname: string, alternatenames: string, population: number): string[] {
  const foldedName = fold(name);
  const candidates = [asciiname, ...alternatenames.split(",")];
  const seen = new Set<string>([foldedName]);
  const kept: string[] = [];
  for (const raw of candidates) {
    const trimmed = raw.trim();
    if (/^[A-Z]{2,4}$/.test(trimmed)) continue; // airport and other codes (YVR, CGN)
    const folded = fold(trimmed);
    if (folded.length < 3 || !/^[a-z0-9][a-z0-9 .'-]*$/.test(folded) || /^[0-9 .'-]+$/.test(folded)) continue;
    if (seen.has(folded)) continue;
    seen.add(folded);
    kept.push(folded);
  }
  // A prefix search for q that matches a shorter alternate also matches any longer one starting with
  // it, and anything that is a prefix of the name already matches on the name.
  const useful = kept.filter((a) => !foldedName.startsWith(a) && !kept.some((b) => b !== a && b.startsWith(a)));
  const cap = ALTERNATE_CAPS.find(([min]) => population >= min)![1];
  return useful.slice(0, cap);
}

/**
 * GeoNames junk filter (owner decision 2026-12-06). Returns the display name to use, or null to drop
 * the row: rows GeoNames marks as duplicates or with a URL in the name, and placeholder names
 * ("Ninguno" = "none"). A bracketed type label such as "[Fraccionamiento]" is stripped; the place is
 * kept. Parentheses are part of real names ("Frankfurt (Oder)") and stay. Rows without a population
 * figure are real places and stay too.
 */
export function cleanName(name: string): string | null {
  if (/\bDUPLICATE\b/i.test(name) || /https?:\/\/|www\./i.test(name)) return null;
  if (/^ninguno\b/i.test(name)) return null;
  const cleaned = name.replace(/\s*\[[^\]]*\]/g, "").trim();
  return cleaned === "" ? null : cleaned;
}

export interface BuildOptions {
  now?: Date;
  /** false produces a name-only index (used to measure the size trade-off) */
  alternates?: boolean;
  /** drop cities with a smaller population (default 0 keeps all of cities1000) */
  minPopulation?: number;
}

export function buildIndex(citiesText: string, admin1Text: string, options: BuildOptions = {}): CityIndex {
  const withAlternates = options.alternates !== false;
  const admin1Names = new Map<string, string>();
  for (const line of admin1Text.split("\n")) {
    if (!line) continue;
    const [code, name] = line.split("\t");
    if (code && name) admin1Names.set(code, name);
  }

  const tz: string[] = [];
  const tzIndex = new Map<string, number>();
  const admin1: string[] = [];
  const admin1Index = new Map<string, number>();
  const intern = (list: string[], map: Map<string, number>, value: string): number => {
    let i = map.get(value);
    if (i === undefined) {
      i = list.length;
      list.push(value);
      map.set(value, i);
    }
    return i;
  };

  const cities: CityRow[] = [];
  for (const line of citiesText.split("\n")) {
    if (!line) continue;
    const c = line.split("\t");
    const [id, rawName, asciiname, alternatenames, lat, lon, , , country, , a1, , , , pop, , , tzName] = c;
    if (!id || !rawName || !country || !tzName) throw new Error(`malformed GeoNames row: ${line.slice(0, 80)}`);
    const name = cleanName(rawName);
    if (name === null) continue;
    const population = Number(pop);
    if (population < (options.minPopulation ?? 0)) continue;
    const key = [fold(name), ...(withAlternates ? selectAlternates(name, asciiname ?? "", alternatenames ?? "", population) : [])];
    const a1Name = a1 ? admin1Names.get(`${country}.${a1}`) : undefined;
    cities.push([
      Number(id),
      name,
      key.join("|"),
      country,
      a1Name ? intern(admin1, admin1Index, a1Name) : null,
      Math.round(Number(lat) * 1e4) / 1e4,
      Math.round(Number(lon) * 1e4) / 1e4,
      intern(tz, tzIndex, tzName),
      population,
    ]);
  }
  cities.sort((a, b) => b[8] - a[8] || a[0] - b[0]);

  return {
    v: 1,
    generated_at: (options.now ?? new Date()).toISOString(),
    attribution: "GeoNames (CC BY 4.0)",
    tz,
    admin1,
    cities,
  };
}

/** Ajv validator for the locked city-index.v1 contract in /schemas. */
export function loadIndexValidator() {
  const ajv = new Ajv2020({ allErrors: true });
  addFormats(ajv);
  ajv.addKeyword({ keyword: "x-search" });
  const schema = JSON.parse(readFileSync(join(repoRoot, "schemas", "city-index.v1.schema.json"), "utf8"));
  return ajv.compile(schema);
}

/** Extract the first file of a zip archive (cities1000.zip holds a single stored/deflated file). */
export function unzipFirst(zip: Buffer): Buffer {
  const eocd = zip.lastIndexOf(Buffer.from([0x50, 0x4b, 0x05, 0x06]));
  if (eocd < 0) throw new Error("not a zip archive");
  const cdOffset = zip.readUInt32LE(eocd + 16);
  if (zip.readUInt32LE(cdOffset) !== 0x02014b50) throw new Error("bad zip central directory");
  const method = zip.readUInt16LE(cdOffset + 10);
  const compressedSize = zip.readUInt32LE(cdOffset + 20);
  const localOffset = zip.readUInt32LE(cdOffset + 42);
  const nameLen = zip.readUInt16LE(localOffset + 26);
  const extraLen = zip.readUInt16LE(localOffset + 28);
  const start = localOffset + 30 + nameLen + extraLen;
  const data = zip.subarray(start, start + compressedSize);
  if (method === 0) return Buffer.from(data);
  if (method === 8) return inflateRawSync(data);
  throw new Error(`unsupported zip method ${method}`);
}

const sha256 = (buf: Buffer) => createHash("sha256").update(buf).digest("hex");

/** Download into the cache once; later runs reuse the file and verify it against the recorded SHA-256. */
async function cachedDownload(cacheDir: string, file: string, refresh: boolean): Promise<Buffer> {
  mkdirSync(cacheDir, { recursive: true });
  const sumsPath = join(cacheDir, "checksums.json");
  const sums: Record<string, string> = existsSync(sumsPath) ? JSON.parse(readFileSync(sumsPath, "utf8")) : {};
  const path = join(cacheDir, file);
  if (!refresh && existsSync(path)) {
    const buf = readFileSync(path);
    if (sums[file] && sums[file] !== sha256(buf)) throw new Error(`${file}: cached file does not match recorded SHA-256; rerun with --refresh`);
    if (!sums[file]) {
      sums[file] = sha256(buf);
      writeFileSync(sumsPath, JSON.stringify(sums, null, 2));
    }
    return buf;
  }
  console.log(`downloading ${BASE_URL}${file}`);
  const res = await fetch(BASE_URL + file);
  if (!res.ok) throw new Error(`download ${file} failed: HTTP ${res.status}`);
  const buf = Buffer.from(await res.arrayBuffer());
  writeFileSync(path, buf);
  sums[file] = sha256(buf);
  writeFileSync(sumsPath, JSON.stringify(sums, null, 2));
  return buf;
}

async function main(): Promise<void> {
  const args = process.argv.slice(2);
  const flag = (name: string) => args.includes(name);
  const outIdx = args.indexOf("--out");
  const out = resolve(outIdx >= 0 ? (args[outIdx + 1] ?? "") : join(repoRoot, "data", "city-index.v1.json"));
  const cacheDir = join(here, ".cache");

  const zip = await cachedDownload(cacheDir, "cities1000.zip", flag("--refresh"));
  const admin1 = await cachedDownload(cacheDir, "admin1CodesASCII.txt", flag("--refresh"));
  const sums = JSON.parse(readFileSync(join(cacheDir, "checksums.json"), "utf8"));
  console.log(`sha256 cities1000.zip ${sums["cities1000.zip"]}`);
  console.log(`sha256 admin1CodesASCII.txt ${sums["admin1CodesASCII.txt"]}`);

  const minIdx = args.indexOf("--min-population");
  const index = buildIndex(unzipFirst(zip).toString("utf8"), admin1.toString("utf8"), {
    alternates: !flag("--no-alternates"),
    minPopulation: minIdx >= 0 ? Number(args[minIdx + 1]) : 0,
  });
  const validate = loadIndexValidator();
  if (!validate(index)) {
    console.error(JSON.stringify(validate.errors?.slice(0, 5), null, 2));
    throw new Error("index does not validate against city-index.v1");
  }

  const json = JSON.stringify(index);
  const gz = gzipSync(json, { level: 9 });
  mkdirSync(dirname(out), { recursive: true });
  writeFileSync(out, json);
  writeFileSync(out + ".gz", gz);
  console.log(`rows: ${index.cities.length}`);
  console.log(`raw: ${statSync(out).size} bytes`);
  console.log(`gz: ${gz.length} bytes (${(gz.length / 1048576).toFixed(2)} MiB) -> ${out}.gz`);
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main().catch((err) => {
    console.error(err);
    process.exit(1);
  });
}
