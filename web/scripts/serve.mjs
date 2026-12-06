// Serves dist/ the way Cloudflare Pages would, including `_redirects` rewrites such as
// /s/* -> the static sky-card shell. `astro preview` cannot do this.
// Usage: node scripts/serve.mjs [--port 4321] [--host 127.0.0.1]
import { createServer } from "node:http";
import { existsSync, readFileSync, statSync, createReadStream } from "node:fs";
import { extname, join, resolve, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { gzipSync } from "node:zlib";
import { parseRedirects, resolvePath } from "./serve-lib.mjs";

const dist = resolve(dirname(fileURLToPath(import.meta.url)), "..", "dist");
const arg = (name, fallback) => {
  const i = process.argv.indexOf(`--${name}`);
  return i >= 0 ? process.argv[i + 1] : fallback;
};
const port = Number(arg("port", "4321"));
const host = arg("host", "127.0.0.1");

const TYPES = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json",
  ".svg": "image/svg+xml",
  ".png": "image/png",
  ".ico": "image/x-icon",
  ".gz": "application/gzip",
  ".txt": "text/plain; charset=utf-8",
};
const COMPRESSIBLE = new Set([".html", ".js", ".css", ".json", ".svg", ".txt"]);

const redirectsFile = join(dist, "_redirects");
const rules = existsSync(redirectsFile) ? parseRedirects(readFileSync(redirectsFile, "utf8")) : [];
const isFile = (p) => {
  const full = join(dist, p);
  return existsSync(full) && statSync(full).isFile();
};

createServer((req, res) => {
  const pathname = decodeURIComponent(new URL(req.url ?? "/", "http://x").pathname);
  const result = resolvePath(pathname, isFile, rules);
  if ("redirect" in result) {
    res.writeHead(result.status, { location: result.redirect });
    res.end();
    return;
  }
  if (!isFile(result.file)) {
    res.writeHead(404, { "content-type": "text/plain; charset=utf-8" });
    res.end("Not found");
    return;
  }
  const full = join(dist, result.file);
  const ext = extname(full);
  const headers = { "content-type": TYPES[ext] ?? "application/octet-stream", "cache-control": "public, max-age=0, must-revalidate" };
  if (COMPRESSIBLE.has(ext) && /\bgzip\b/.test(String(req.headers["accept-encoding"]))) {
    const body = gzipSync(readFileSync(full));
    res.writeHead(result.status, { ...headers, "content-encoding": "gzip", vary: "accept-encoding", "content-length": body.length });
    res.end(body);
    return;
  }
  res.writeHead(result.status, { ...headers, "content-length": statSync(full).size });
  createReadStream(full).pipe(res);
}).listen(port, host, () => console.log(`serving dist/ at http://${host}:${port}/`));
