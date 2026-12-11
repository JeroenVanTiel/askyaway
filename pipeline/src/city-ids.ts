// City id set and metadata, derived from data/city-index.v1.json.gz at build time
// (scripts/gen-city-lookup.ts writes src/generated/city-lookup.bin before every bundle).
//
// The Worker needs name, country, admin1, coordinates and time zone for any city_id, and the id
// set doubles as the 404 check. The full index search keys are not needed, so this keeps only the
// place-file city block in a compact binary table sorted by id:
//   header   magic "MCL2" and 5 little-endian u32: count, tzBytes, admin1Bytes, namesBytes, idBytes
//   text     tz names, admin1 names, city names (each "\n"-separated UTF-8)
//   ids      delta-encoded varints (ids ascending)
//   columns  country (2 ASCII bytes), admin1 index (u16, 0xFFFF = none), tz index (u16),
//            lat and lon (i32, degrees x 10000), land code (u8, city-index column 9), each `count`
//            entries long
import type { CityMeta } from "./build.ts";

/** Shape of data/city-index.v1.json.gz (schemas/city-index.v1.schema.json), the parts used here. */
export interface CityIndexData {
  tz: string[];
  admin1: string[];
  /** id, name, search key, country, admin1 index, lat, lon, tz index, population, land code */
  cities: Array<[number, string, string, string, number | null, number, number, number, number, number?]>;
}

export interface CityLookup {
  (id: string): CityMeta | null;
  readonly size: number;
}

const MAGIC = [0x4d, 0x43, 0x4c, 0x32]; // "MCL2"
/** Landscapes by land code (city-index.v1 column 9). */
const LANDS = ["hills", "mountains", "coast", "dunes", "city"] as const;
const NO_ADMIN1 = 0xffff;
const COORD_SCALE = 10_000;
const HEADER_BYTES = 4 + 5 * 4;

/** Node-side: builds the binary table. */
export function encodeCityLookup(index: CityIndexData): Uint8Array {
  const rows = [...index.cities].sort((a, b) => a[0] - b[0]);
  const enc = new TextEncoder();
  const tz = enc.encode(index.tz.join("\n"));
  const admin1 = enc.encode(index.admin1.join("\n"));
  const names = enc.encode(rows.map((r) => r[1]).join("\n"));

  const idBytes: number[] = [];
  let prev = 0;
  for (const r of rows) {
    let delta = r[0] - prev;
    prev = r[0];
    while (delta >= 0x80) {
      idBytes.push((delta & 0x7f) | 0x80);
      delta = Math.floor(delta / 128);
    }
    idBytes.push(delta);
  }

  const n = rows.length;
  const total = HEADER_BYTES + tz.length + admin1.length + names.length + idBytes.length + n * (2 + 2 + 2 + 4 + 4 + 1);
  const out = new Uint8Array(total);
  const view = new DataView(out.buffer);
  out.set(MAGIC, 0);
  [n, tz.length, admin1.length, names.length, idBytes.length].forEach((v, i) => view.setUint32(4 + i * 4, v, true));

  let o = HEADER_BYTES;
  for (const part of [tz, admin1, names, Uint8Array.from(idBytes)]) {
    out.set(part, o);
    o += part.length;
  }
  const country = o;
  const adm = country + n * 2;
  const tzCol = adm + n * 2;
  const latCol = tzCol + n * 2;
  const lonCol = latCol + n * 4;
  const landCol = lonCol + n * 4;
  rows.forEach((r, i) => {
    out[country + i * 2] = r[3].charCodeAt(0);
    out[country + i * 2 + 1] = r[3].charCodeAt(1);
    view.setUint16(adm + i * 2, r[4] === null ? NO_ADMIN1 : r[4], true);
    view.setUint16(tzCol + i * 2, r[7], true);
    view.setInt32(latCol + i * 4, Math.round(r[5] * COORD_SCALE), true);
    view.setInt32(lonCol + i * 4, Math.round(r[6] * COORD_SCALE), true);
    out[landCol + i] = r[9] ?? 0;
  });
  return out;
}

/** Worker-side: opens the binary table. Cheap to build; names are split once. */
export function decodeCityLookup(bytes: Uint8Array): CityLookup {
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  if (MAGIC.some((m, i) => bytes[i] !== m)) throw new Error("city lookup: bad magic");
  const [n, tzLen, admin1Len, namesLen, idLen] = [1, 2, 3, 4, 5].map((i) => view.getUint32(i * 4, true)) as [number, number, number, number, number];

  const dec = new TextDecoder();
  let o = HEADER_BYTES;
  const text = (len: number): string[] => {
    const s = dec.decode(bytes.subarray(o, o + len));
    o += len;
    return s.length === 0 ? [] : s.split("\n");
  };
  const tz = text(tzLen);
  const admin1 = text(admin1Len);
  const names = text(namesLen);

  const ids = new Uint32Array(n);
  let p = o;
  let acc = 0;
  for (let i = 0; i < n; i++) {
    let delta = 0;
    let mul = 1;
    for (;;) {
      const byte = bytes[p++]!;
      delta += (byte & 0x7f) * mul;
      if (byte < 0x80) break;
      mul *= 128;
    }
    acc += delta;
    ids[i] = acc;
  }
  o += idLen;
  const country = o;
  const adm = country + n * 2;
  const tzCol = adm + n * 2;
  const latCol = tzCol + n * 2;
  const lonCol = latCol + n * 4;
  const landCol = lonCol + n * 4;

  const find = ((id: string): CityMeta | null => {
    if (!/^[0-9]{1,10}$/.test(id)) return null;
    const want = Number(id);
    let lo = 0;
    let hi = n - 1;
    while (lo <= hi) {
      const mid = (lo + hi) >> 1;
      const v = ids[mid]!;
      if (v === want) {
        const a = view.getUint16(adm + mid * 2, true);
        return {
          id,
          name: names[mid]!,
          country: String.fromCharCode(bytes[country + mid * 2]!, bytes[country + mid * 2 + 1]!),
          ...(a === NO_ADMIN1 ? {} : { admin1: admin1[a]! }),
          lat: view.getInt32(latCol + mid * 4, true) / COORD_SCALE,
          lon: view.getInt32(lonCol + mid * 4, true) / COORD_SCALE,
          tz: tz[view.getUint16(tzCol + mid * 2, true)]!,
          land: LANDS[bytes[landCol + mid]!] ?? "hills",
        };
      }
      if (v < want) lo = mid + 1;
      else hi = mid - 1;
    }
    return null;
  }) as CityLookup;
  Object.defineProperty(find, "size", { value: n });
  return find;
}
