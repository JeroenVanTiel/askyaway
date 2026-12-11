// Builds data/city-index.v1.json(.gz) from GeoNames cities1000 (CC BY 4.0). See README.md.
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, statSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { gzipSync, inflateRawSync } from "node:zlib";
import Ajv2020 from "ajv/dist/2020.js";
import addFormats from "ajv-formats";
import { fold } from "../../packages/city-search/src/fold.ts";
import { NE_COASTLINE, NE_REGIONS, NE_URL, coastDistance, insideAny, readDbf, readShapes, unzipEntry } from "./natural-earth.ts";

const here = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(here, "..", "..");
const BASE_URL = "https://download.geonames.org/export/dump/";

/** id, name, search key, country, admin1 index, lat, lon, tz index, population, land (see LANDS). */
export type CityRow = [number, string, string, string, number | null, number, number, number, number, number];

/** Landscape codes of column 9 (sky art v3 grounds). */
export const LANDS = ["hills", "mountains", "coast", "dunes", "city"] as const;
export type Land = (typeof LANDS)[number];
/** City skyline from this population (owner decision, 2026-12-12). */
export const CITY_POPULATION = 250_000;
/** Mountains: terrain at least this high (m), or this much relief within RELIEF_KM. */
export const MOUNTAIN_DEM_M = 1500;
export const MOUNTAIN_RELIEF_M = 500;
export const RELIEF_KM = 20;
/** Coast: within this distance (km) of the Natural Earth 1:10m coastline. */
export const COAST_KM = 5;
/**
 * Natural Earth "Desert" regions that are not sand or bare desert on the ground (a farmed plain and a
 * dry forest), left out of the dunes landscape.
 */
export const NOT_DESERT = ["PUNJAB", "CAATINGAS"];

/** Where a place lies: on the coast, in a desert. */
export interface Geography {
  coast: (lat: number, lon: number) => boolean;
  desert: (lat: number, lon: number) => boolean;
}

/**
 * Landscape for one city, first match wins: a city skyline, the coast, mountains, desert dunes, else
 * the default hills.
 */
export function landOf(population: number, dem: number | null, relief: number, coast = false, desert = false): Land {
  if (population >= CITY_POPULATION) return "city";
  if (coast) return "coast";
  if ((dem !== null && dem >= MOUNTAIN_DEM_M) || relief >= MOUNTAIN_RELIEF_M) return "mountains";
  if (desert) return "dunes";
  return "hills";
}

/** Coast and desert tests from the two Natural Earth archives (zipped shapefiles). */
export function geographyFrom(coastlineZip: Buffer, regionsZip: Buffer): Geography {
  const near = coastDistance(readShapes(unzipEntry(coastlineZip, ".shp")).flat(), COAST_KM);
  const records = readDbf(unzipEntry(regionsZip, ".dbf"));
  const shapes = readShapes(unzipEntry(regionsZip, ".shp"));
  const deserts = shapes.filter((_, i) => records[i]?.FEATURECLA === "Desert" && !NOT_DESERT.includes(records[i]?.NAME ?? ""));
  const inside = insideAny(deserts);
  return { coast: (lat, lon) => near(lat, lon) < Infinity, desert: inside };
}

interface Spot {
  lat: number;
  lon: number;
  /** GeoNames `dem` (SRTM3 or GTOPO30, metres); null when missing or -9999 (sea). */
  dem: number | null;
}

/**
 * Relief around each place: the highest `dem` of any cities1000 place within RELIEF_KM, minus its
 * own. GeoNames gives no terrain grid, so the neighbouring towns stand in for the slopes around a place.
 */
export function reliefs(spots: Spot[]): number[] {
  const cell = 0.25;
  const grid = new Map<string, number[]>();
  const keyOf = (la: number, lo: number) => `${Math.floor(la / cell)},${Math.floor(lo / cell)}`;
  spots.forEach((s, i) => {
    const k = keyOf(s.lat, s.lon);
    const list = grid.get(k);
    if (list) list.push(i);
    else grid.set(k, [i]);
  });
  return spots.map((s) => {
    if (s.dem === null) return 0;
    let top = s.dem;
    const cy = Math.floor(s.lat / cell);
    const cos = Math.max(0.05, Math.cos((s.lat * Math.PI) / 180));
    const gy = Math.ceil(RELIEF_KM / (111 * cell));
    const gx = Math.min(720, Math.ceil(RELIEF_KM / (111 * cell * cos)));
    const cx = Math.floor(s.lon / cell);
    for (let dy = -gy; dy <= gy; dy++) {
      for (let dx = -gx; dx <= gx; dx++) {
        for (const j of grid.get(`${cy + dy},${cx + dx}`) ?? []) {
          const o = spots[j] as Spot;
          if (o.dem === null || o.dem <= top) continue;
          if (Math.hypot((o.lat - s.lat) * 111, (o.lon - s.lon) * 111 * cos) <= RELIEF_KM) top = o.dem;
        }
      }
    }
    return top - s.dem;
  });
}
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
  /** coast and desert tests; without them no city is coast or dunes */
  geography?: Geography;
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

  const lines = citiesText.split("\n").filter(Boolean);
  const spots: Spot[] = lines.map((line) => {
    const c = line.split("\t");
    const dem = c[16] ? Number(c[16]) : NaN;
    return { lat: Number(c[4]), lon: Number(c[5]), dem: Number.isFinite(dem) && dem > -9999 ? dem : null };
  });
  const relief = reliefs(spots);

  const cities: CityRow[] = [];
  for (const [n, line] of lines.entries()) {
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
      LANDS.indexOf(landOf(population, (spots[n] as Spot).dem, relief[n] as number,
        options.geography?.coast(Number(lat), Number(lon)), options.geography?.desert(Number(lat), Number(lon)))),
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
async function cachedDownload(cacheDir: string, file: string, refresh: boolean, baseUrl = BASE_URL): Promise<Buffer> {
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
  console.log(`downloading ${baseUrl}${file}`);
  const res = await fetch(baseUrl + file);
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
  const neDir = join(cacheDir, "naturalearth");
  const geography = geographyFrom(await cachedDownload(neDir, NE_COASTLINE, flag("--refresh"), NE_URL),
    await cachedDownload(neDir, NE_REGIONS, flag("--refresh"), NE_URL));

  const minIdx = args.indexOf("--min-population");
  const index = buildIndex(unzipFirst(zip).toString("utf8"), admin1.toString("utf8"), {
    alternates: !flag("--no-alternates"),
    minPopulation: minIdx >= 0 ? Number(args[minIdx + 1]) : 0,
    geography,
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
  console.log(`lands: ${LANDS.map((l, i) => `${l} ${index.cities.filter((c) => c[9] === i).length}`).join(", ")}`);
  console.log(`raw: ${statSync(out).size} bytes`);
  console.log(`gz: ${gz.length} bytes (${(gz.length / 1048576).toFixed(2)} MiB) -> ${out}.gz`);
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main().catch((err) => {
    console.error(err);
    process.exit(1);
  });
}
