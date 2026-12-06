import { mkdirSync, mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { checkStrings } from "./check-strings.ts";

const repoRoot = resolve(dirname(fileURLToPath(import.meta.url)), "..");

function makeDir(en: object | null, nl: object | null) {
  const dir = mkdtempSync(join(tmpdir(), "check-strings-"));
  mkdirSync(dir, { recursive: true });
  if (en) writeFileSync(join(dir, "en.json"), JSON.stringify(en));
  if (nl) writeFileSync(join(dir, "nl.json"), JSON.stringify(nl));
  return dir;
}

describe("checkStrings", () => {
  it("passes when key sets are identical", () => {
    expect(checkStrings(makeDir({ "onb.title": "Hi" }, { "onb.title": "Hoi" }))).toEqual([]);
  });

  it("fails when a key exists in en.json but not nl.json", () => {
    const errors = checkStrings(makeDir({ "a.x": "x", "a.y": "y" }, { "a.x": "x" }));
    expect(errors.join("\n")).toMatch(/a\.y.*nl\.json/);
  });

  it("fails when a key exists in nl.json but not en.json", () => {
    const errors = checkStrings(makeDir({ "a.x": "x" }, { "a.x": "x", "a.z": "z" }));
    expect(errors.join("\n")).toMatch(/a\.z.*en\.json/);
  });

  it("fails when a catalogue is missing", () => {
    expect(checkStrings(makeDir({ "a.x": "x" }, null)).length).toBeGreaterThan(0);
  });

  it("fails on empty values", () => {
    const errors = checkStrings(makeDir({ "a.x": "" }, { "a.x": "x" }));
    expect(errors.join("\n")).toMatch(/a\.x.*empty/);
  });
});

describe("repository catalogues", () => {
  it("/docs/strings en.json and nl.json have identical keys", () => {
    expect(checkStrings(join(repoRoot, "docs", "strings"))).toEqual([]);
  });
});
