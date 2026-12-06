import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import Ajv2020 from "ajv/dist/2020.js";
import addFormats from "ajv-formats";

export const MAX_PLACE_FILE_BYTES = 24000;
const PLACE_FILE_SCHEMA_ID = "place-file.v1";

export interface ValidationResult {
  errors: string[];
  schemas: number;
  fixtures: number;
}

function listJson(dir: string, suffix: string): string[] {
  if (!existsSync(dir)) return [];
  return readdirSync(dir)
    .filter((f) => f.endsWith(suffix))
    .sort();
}

/** Compile every /schemas/*.schema.json (draft 2020-12) and validate place-file fixtures. */
export function validateSchemas(root: string): ValidationResult {
  const errors: string[] = [];
  const schemaDir = join(root, "schemas");
  const fixtureDir = join(root, "fixtures", "place-files");

  const ajv = new Ajv2020({ allErrors: true });
  addFormats(ajv);

  const schemaFiles = listJson(schemaDir, ".schema.json");

  // Contracts use `x-*` annotation keywords (e.g. x-search, x-fcm); register them so strict mode
  // still rejects genuine typos.
  const extKeywords = new Set<string>();
  const collect = (node: unknown): void => {
    if (Array.isArray(node)) return node.forEach(collect);
    if (node && typeof node === "object") {
      for (const [k, v] of Object.entries(node)) {
        if (k.startsWith("x-")) extKeywords.add(k);
        collect(v);
      }
    }
  };
  for (const file of schemaFiles) {
    try {
      collect(JSON.parse(readFileSync(join(schemaDir, file), "utf8")));
    } catch {
      // reported when the schema is added below
    }
  }
  for (const keyword of extKeywords) ajv.addKeyword({ keyword });

  if (schemaFiles.length === 0) errors.push(`no *.schema.json files found in ${schemaDir}`);

  let compiled = 0;
  for (const file of schemaFiles) {
    try {
      ajv.addSchema(JSON.parse(readFileSync(join(schemaDir, file), "utf8")), file);
    } catch (e) {
      errors.push(`schema ${file}: ${(e as Error).message}`);
    }
  }
  for (const file of schemaFiles) {
    try {
      const schema = JSON.parse(readFileSync(join(schemaDir, file), "utf8"));
      if (!ajv.getSchema(schema.$id ?? file)) throw new Error("schema was not registered");
      compiled++;
    } catch (e) {
      errors.push(`schema ${file} does not compile: ${(e as Error).message}`);
    }
  }

  const fixtureFiles = listJson(fixtureDir, ".json");
  let validate: ReturnType<typeof ajv.getSchema>;
  try {
    validate = ajv.getSchema(PLACE_FILE_SCHEMA_ID);
  } catch {
    validate = undefined; // compile failure already reported above
  }
  if (fixtureFiles.length && !validate) {
    errors.push(`schema ${PLACE_FILE_SCHEMA_ID} not available; cannot validate place files`);
  }
  for (const file of fixtureFiles) {
    const path = join(fixtureDir, file);
    const bytes = statSync(path).size;
    if (bytes >= MAX_PLACE_FILE_BYTES) {
      errors.push(`${file}: ${bytes} bytes, must be < ${MAX_PLACE_FILE_BYTES} bytes`);
    }
    if (!validate) continue;
    try {
      const data = JSON.parse(readFileSync(path, "utf8"));
      if (!validate(data)) {
        const detail = (validate.errors ?? [])
          .map((er) => `${er.instancePath || "/"} ${er.message}`)
          .join("; ");
        errors.push(`${file}: does not validate against ${PLACE_FILE_SCHEMA_ID}: ${detail}`);
      }
    } catch (e) {
      errors.push(`${file}: ${(e as Error).message}`);
    }
  }

  // Compiled data tables: /data/important-days.v1.json against important-days.v1.
  const tablePath = join(root, "data", "important-days.v1.json");
  if (existsSync(tablePath)) {
    try {
      const validateTable = ajv.getSchema("important-days.v1");
      if (!validateTable) throw new Error("schema important-days.v1 not available");
      if (!validateTable(JSON.parse(readFileSync(tablePath, "utf8")))) {
        const detail = (validateTable.errors ?? [])
          .map((er) => `${er.instancePath || "/"} ${er.message}`)
          .join("; ");
        errors.push(`important-days.v1.json: does not validate against important-days.v1: ${detail}`);
      }
    } catch (e) {
      errors.push(`important-days.v1.json: ${(e as Error).message}`);
    }
  }

  return { errors, schemas: compiled, fixtures: fixtureFiles.length };
}

const isMain = process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
  const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
  const r = validateSchemas(root);
  if (r.errors.length) {
    console.error(r.errors.map((e) => `FAIL ${e}`).join("\n"));
    process.exit(1);
  }
  console.log(`OK: ${r.schemas} schemas compile, ${r.fixtures} place files validate`);
}
