// Natural Earth 1:10m physical data (public domain) for the coast and dunes landscapes: the coastline
// and the desert regions. Minimal readers for the zipped shapefiles; see README.md "Land (column 9)".
import { inflateRawSync } from "node:zlib";

export const NE_URL = "https://naciscdn.org/naturalearth/10m/physical/";
export const NE_COASTLINE = "ne_10m_coastline.zip";
export const NE_REGIONS = "ne_10m_geography_regions_polys.zip";

/** One file of a zip archive by name suffix (e.g. ".shp"). */
export function unzipEntry(zip: Buffer, suffix: string): Buffer {
  const eocd = zip.lastIndexOf(Buffer.from([0x50, 0x4b, 0x05, 0x06]));
  if (eocd < 0) throw new Error("not a zip archive");
  const count = zip.readUInt16LE(eocd + 10);
  let p = zip.readUInt32LE(eocd + 16);
  for (let i = 0; i < count; i++) {
    if (zip.readUInt32LE(p) !== 0x02014b50) throw new Error("bad zip central directory");
    const method = zip.readUInt16LE(p + 10);
    const size = zip.readUInt32LE(p + 20);
    const nameLen = zip.readUInt16LE(p + 28);
    const extraLen = zip.readUInt16LE(p + 30);
    const commentLen = zip.readUInt16LE(p + 32);
    const local = zip.readUInt32LE(p + 42);
    const name = zip.subarray(p + 46, p + 46 + nameLen).toString("utf8");
    if (name.endsWith(suffix)) {
      const start = local + 30 + zip.readUInt16LE(local + 26) + zip.readUInt16LE(local + 28);
      const data = zip.subarray(start, start + size);
      if (method === 0) return Buffer.from(data);
      if (method === 8) return inflateRawSync(data);
      throw new Error(`unsupported zip method ${method}`);
    }
    p += 46 + nameLen + extraLen + commentLen;
  }
  throw new Error(`no *${suffix} in zip`);
}

/** [lon, lat] points of each part of each record (polyline or polygon shapefile). */
export function readShapes(shp: Buffer): Array<Array<Array<[number, number]>>> {
  const out: Array<Array<Array<[number, number]>>> = [];
  let p = 100;
  while (p + 8 <= shp.length) {
    const len = shp.readInt32BE(p + 4) * 2;
    const c = p + 8;
    const type = shp.readInt32LE(c);
    const parts: Array<Array<[number, number]>> = [];
    if (type === 3 || type === 5) {
      const numParts = shp.readInt32LE(c + 36);
      const numPoints = shp.readInt32LE(c + 40);
      const starts = Array.from({ length: numParts }, (_, i) => shp.readInt32LE(c + 44 + 4 * i));
      const pts = c + 44 + 4 * numParts;
      for (let i = 0; i < numParts; i++) {
        const end = i + 1 < numParts ? starts[i + 1]! : numPoints;
        const part: Array<[number, number]> = [];
        for (let k = starts[i]!; k < end; k++) part.push([shp.readDoubleLE(pts + 16 * k), shp.readDoubleLE(pts + 16 * k + 8)]);
        parts.push(part);
      }
    }
    out.push(parts);
    p = c + len;
  }
  return out;
}

/** Text fields of each dBase record. */
export function readDbf(dbf: Buffer): Array<Record<string, string>> {
  const count = dbf.readUInt32LE(4);
  const headerLen = dbf.readUInt16LE(8);
  const recordLen = dbf.readUInt16LE(10);
  const fields: Array<{ name: string; len: number; at: number }> = [];
  let at = 1;
  for (let p = 32; dbf[p] !== 0x0d; p += 32) {
    const name = dbf.subarray(p, p + 11).toString("latin1").replace(/\0.*$/, "");
    const len = dbf[p + 16]!;
    fields.push({ name, len, at });
    at += len;
  }
  return Array.from({ length: count }, (_, i) => {
    const r = headerLen + i * recordLen;
    return Object.fromEntries(fields.map((f) => [f.name, dbf.subarray(r + f.at, r + f.at + f.len).toString("utf8").trim()]));
  });
}

const CELL = 0.25;
const key = (la: number, lo: number) => `${Math.floor(la / CELL)},${Math.floor(lo / CELL)}`;

/** Distance (km) from a point to the nearest coastline within `maxKm`, else Infinity. */
export function coastDistance(lines: Array<Array<[number, number]>>, maxKm: number): (lat: number, lon: number) => number {
  // Each segment goes into every grid cell its box (grown by maxKm) touches.
  const grid = new Map<string, number[]>();
  const segs: number[] = [];
  const pad = maxKm / 111;
  for (const line of lines) {
    for (let i = 1; i < line.length; i++) {
      const [x1, y1] = line[i - 1]!, [x2, y2] = line[i]!;
      const s = segs.length;
      segs.push(x1, y1, x2, y2);
      const cosPad = pad / Math.max(0.05, Math.cos((Math.max(Math.abs(y1), Math.abs(y2)) * Math.PI) / 180));
      for (let a = Math.floor((Math.min(y1, y2) - pad) / CELL); a <= Math.floor((Math.max(y1, y2) + pad) / CELL); a++) {
        for (let b = Math.floor((Math.min(x1, x2) - cosPad) / CELL); b <= Math.floor((Math.max(x1, x2) + cosPad) / CELL); b++) {
          const k = `${a},${b}`;
          const list = grid.get(k);
          if (list) list.push(s);
          else grid.set(k, [s]);
        }
      }
    }
  }
  return (lat, lon) => {
    const cos = Math.cos((lat * Math.PI) / 180);
    let best = Infinity;
    for (const s of grid.get(key(lat, lon)) ?? []) {
      // Local flat projection in km around the point.
      const ax = (segs[s]! - lon) * 111 * cos, ay = (segs[s + 1]! - lat) * 111;
      const bx = (segs[s + 2]! - lon) * 111 * cos, by = (segs[s + 3]! - lat) * 111;
      const dx = bx - ax, dy = by - ay, l2 = dx * dx + dy * dy;
      const t = l2 > 0 ? Math.max(0, Math.min(1, -(ax * dx + ay * dy) / l2)) : 0;
      best = Math.min(best, Math.hypot(ax + t * dx, ay + t * dy));
    }
    return best <= maxKm ? best : Infinity;
  };
}

/** Point-in-polygon test over polygons given as rings (even-odd, so holes count). */
export function insideAny(polygons: Array<Array<Array<[number, number]>>>): (lat: number, lon: number) => boolean {
  const boxes = polygons.map((rings) => {
    let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
    for (const ring of rings) for (const [x, y] of ring) { x0 = Math.min(x0, x); x1 = Math.max(x1, x); y0 = Math.min(y0, y); y1 = Math.max(y1, y); }
    return [x0, y0, x1, y1] as const;
  });
  return (lat, lon) =>
    polygons.some((rings, i) => {
      const [x0, y0, x1, y1] = boxes[i]!;
      if (lon < x0 || lon > x1 || lat < y0 || lat > y1) return false;
      let inside = false;
      for (const ring of rings) {
        for (let a = 0, b = ring.length - 1; a < ring.length; b = a++) {
          const [xa, ya] = ring[a]!, [xb, yb] = ring[b]!;
          if (ya > lat !== yb > lat && lon < ((xb - xa) * (lat - ya)) / (yb - ya) + xa) inside = !inside;
        }
      }
      return inside;
    });
}
