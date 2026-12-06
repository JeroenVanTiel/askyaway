// Copies build-time assets that live outside /web into public/ so they ship with the site.
// The 6.7 MB city index is fetched by the place page only (lazy), never by other pages.
import { copyFileSync, existsSync, mkdirSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const web = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const repo = resolve(web, "..");
const assets = [["data/city-index.v1.json.gz", "public/city-index.v1.json.gz"]];

for (const [from, to] of assets) {
  const src = join(repo, from);
  if (!existsSync(src)) throw new Error(`missing build asset ${from}`);
  mkdirSync(dirname(join(web, to)), { recursive: true });
  copyFileSync(src, join(web, to));
}
