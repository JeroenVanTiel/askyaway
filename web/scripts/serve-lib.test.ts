import { describe, expect, it } from "vitest";
import { parseRedirects, resolvePath } from "./serve-lib.mjs";

const rules = parseRedirects(`
# comment
/s/*  /s/_/  200
/old  /new/  301
`);

const files = new Set(["/index.html", "/en/index.html", "/s/_/index.html", "/404.html", "/city-index.v1.json.gz"]);
const exists = (p: string) => files.has(p);

describe("parseRedirects", () => {
  it("skips comments and blank lines and reads from, to and status", () => {
    expect(rules).toEqual([
      { from: "/s/*", to: "/s/_/", status: 200 },
      { from: "/old", to: "/new/", status: 301 },
    ]);
  });
});

describe("resolvePath (Cloudflare Pages static semantics)", () => {
  it("serves a file when it exists", () => {
    expect(resolvePath("/city-index.v1.json.gz", exists, rules)).toEqual({ file: "/city-index.v1.json.gz", status: 200 });
  });

  it("serves directory index files", () => {
    expect(resolvePath("/en/", exists, rules)).toEqual({ file: "/en/index.html", status: 200 });
    expect(resolvePath("/", exists, rules)).toEqual({ file: "/index.html", status: 200 });
  });

  it("rewrites unknown /s/<id>/ paths to the static shell with status 200", () => {
    expect(resolvePath("/s/1717512/", exists, rules)).toEqual({ file: "/s/_/index.html", status: 200 });
    expect(resolvePath("/s/abc", exists, rules)).toEqual({ file: "/s/_/index.html", status: 200 });
  });

  it("does not rewrite the shell itself or unrelated paths", () => {
    expect(resolvePath("/s/_/", exists, rules)).toEqual({ file: "/s/_/index.html", status: 200 });
    expect(resolvePath("/nope/", exists, rules)).toEqual({ file: "/404.html", status: 404 });
  });

  it("redirects with a Location for 30x rules", () => {
    expect(resolvePath("/old", exists, rules)).toEqual({ redirect: "/new/", status: 301 });
  });

  it("refuses path traversal", () => {
    expect(resolvePath("/../package.json", exists, rules)).toEqual({ file: "/404.html", status: 404 });
  });
});
