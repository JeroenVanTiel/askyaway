// Writes the decompressed city index (data/city-index.v1.json) from the committed .gz.
// Used by the Swift tests: Foundation on Windows has no gzip. The raw file is gitignored.
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { gunzipSync } from "node:zlib";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const gz = join(root, "data", "city-index.v1.json.gz");
const out = join(root, "data", "city-index.v1.json");
const raw = gunzipSync(readFileSync(gz));
writeFileSync(out, raw);
console.log(`wrote ${out} (${raw.length} bytes)`);
