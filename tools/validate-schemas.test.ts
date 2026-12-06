import { mkdirSync, mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { MAX_PLACE_FILE_BYTES, validateSchemas } from "./validate-schemas.ts";

const repoRoot = resolve(dirname(fileURLToPath(import.meta.url)), "..");

const tinySchema = {
  $schema: "https://json-schema.org/draft/2020-12/schema",
  $id: "place-file.v1",
  type: "object",
  required: ["v"],
  properties: { v: { const: 1 }, pad: { type: "string" } },
};

function makeRoot(opts: { schema?: object | null; fixtures?: Record<string, string> }) {
  const root = mkdtempSync(join(tmpdir(), "validate-schemas-"));
  mkdirSync(join(root, "schemas"));
  mkdirSync(join(root, "fixtures", "place-files"), { recursive: true });
  if (opts.schema !== null) {
    writeFileSync(
      join(root, "schemas", "place-file.v1.schema.json"),
      JSON.stringify(opts.schema ?? tinySchema),
    );
  }
  for (const [name, body] of Object.entries(opts.fixtures ?? {})) {
    writeFileSync(join(root, "fixtures", "place-files", name), body);
  }
  return root;
}

describe("validateSchemas", () => {
  it("fails when /schemas contains no schemas", () => {
    const r = validateSchemas(makeRoot({ schema: null }));
    expect(r.errors.join("\n")).toMatch(/no .*schema/i);
  });

  it("fails when a schema does not compile", () => {
    const r = validateSchemas(makeRoot({ schema: { ...tinySchema, type: "nonsense" } }));
    expect(r.errors.length).toBeGreaterThan(0);
  });

  it("passes with a valid schema and fixture", () => {
    const r = validateSchemas(makeRoot({ fixtures: { "a.json": '{"v":1}' } }));
    expect(r.errors).toEqual([]);
    expect(r.fixtures).toBe(1);
  });

  it("fails when a place file does not validate", () => {
    const r = validateSchemas(makeRoot({ fixtures: { "bad.json": '{"v":2}' } }));
    expect(r.errors.join("\n")).toMatch(/bad\.json/);
  });

  it("fails when a place file is too large", () => {
    const big = JSON.stringify({ v: 1, pad: "x".repeat(MAX_PLACE_FILE_BYTES) });
    const r = validateSchemas(makeRoot({ fixtures: { "big.json": big } }));
    expect(r.errors.join("\n")).toMatch(/big\.json.*bytes/);
  });
});

describe("important-days table", () => {
  const daysSchema = {
    $schema: "https://json-schema.org/draft/2020-12/schema",
    $id: "important-days.v1",
    type: "object",
    required: ["v", "rules"],
    properties: { v: { const: 1 }, rules: { type: "array" } },
  };

  function rootWithTable(table: string | null) {
    const root = makeRoot({});
    writeFileSync(join(root, "schemas", "important-days.v1.schema.json"), JSON.stringify(daysSchema));
    if (table !== null) {
      mkdirSync(join(root, "data"));
      writeFileSync(join(root, "data", "important-days.v1.json"), table);
    }
    return root;
  }

  it("validates /data/important-days.v1.json against important-days.v1", () => {
    const r = validateSchemas(rootWithTable('{"v":1,"rules":[]}'));
    expect(r.errors).toEqual([]);
  });

  it("fails when the table does not validate", () => {
    const r = validateSchemas(rootWithTable('{"v":2,"rules":[]}'));
    expect(r.errors.join("\n")).toMatch(/important-days\.v1\.json.*does not validate/);
  });

  it("is skipped when there is no table", () => {
    expect(validateSchemas(rootWithTable(null)).errors).toEqual([]);
  });
});

describe("repository contracts", () => {
  it("all published schemas compile and all place-file fixtures validate", () => {
    const r = validateSchemas(repoRoot);
    expect(r.errors).toEqual([]);
    expect(r.schemas).toBeGreaterThanOrEqual(5);
  });
});
