// Request resolution for the local static server. It mirrors what Cloudflare Pages does with the
// files in dist/: serve the file, serve a directory index, apply `_redirects` rules (a 200 rule is a
// rewrite), and otherwise answer 404 with /404.html.

/** Parses Cloudflare `_redirects` text: `from to [status]` per line, `#` for comments. */
export function parseRedirects(text) {
  return text
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter((line) => line !== "" && !line.startsWith("#"))
    .map((line) => {
      const [from, to, status] = line.split(/\s+/);
      return { from, to, status: status ? Number(status) : 302 };
    });
}

function matches(from, pathname) {
  if (from.endsWith("/*")) return pathname.startsWith(from.slice(0, -1));
  return pathname === from || pathname === from + "/";
}

/**
 * @param {string} pathname URL path starting with "/"
 * @param {(path: string) => boolean} exists whether a file exists in the build output
 * @param {Array<{from: string, to: string, status: number}>} rules
 * @returns {{file: string, status: number} | {redirect: string, status: number}}
 */
export function resolvePath(pathname, exists, rules) {
  const notFound = { file: "/404.html", status: 404 };
  if (pathname.split("/").includes("..")) return notFound;

  const lookup = (p) => {
    if (p.endsWith("/") && exists(p + "index.html")) return p + "index.html";
    if (exists(p)) return p;
    if (!p.endsWith("/") && exists(p + "/index.html")) return p + "/index.html";
    return null;
  };

  const direct = lookup(pathname);
  if (direct) return { file: direct, status: 200 };

  const rule = rules.find((r) => matches(r.from, pathname));
  if (rule) {
    if (rule.status >= 300 && rule.status < 400) return { redirect: rule.to, status: rule.status };
    const target = lookup(rule.to);
    if (target) return { file: target, status: 200 };
  }
  return notFound;
}
