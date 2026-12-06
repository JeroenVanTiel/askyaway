// Derives src/generated/city-lookup.bin from data/city-index.v1.json.gz (the S03 index).
// Run by wrangler before every bundle ([build] in wrangler.toml) and by `npm run gen:city-lookup`.
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { gunzipSync } from "node:zlib";
import { encodeCityLookup, type CityIndexData } from "../src/city-ids.ts";

const here = dirname(fileURLToPath(import.meta.url));
const index = JSON.parse(gunzipSync(readFileSync(join(here, "..", "..", "data", "city-index.v1.json.gz"))).toString("utf8")) as CityIndexData;
const bytes = encodeCityLookup(index);
const outDir = join(here, "..", "src", "generated");
mkdirSync(outDir, { recursive: true });
writeFileSync(join(outDir, "city-lookup.bin"), bytes);
console.log(`city-lookup.bin: ${index.cities.length} cities, ${bytes.length} bytes`);
