// Pre-compiles schemas/place-file.v1.schema.json into a standalone validator module.
// Workers forbid code generation from strings, so Ajv cannot compile the schema at runtime.
// The output is committed; test/build.test.ts fails when it is out of date. Regenerate with
//   npx tsx pipeline/scripts/gen-validators.ts
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import Ajv2020 from "ajv/dist/2020.js";
import standaloneCode from "ajv/dist/standalone/index.js";
import addFormats from "ajv-formats";

export function generatePlaceFileValidator(schema: object): string {
  const ajv = new Ajv2020({ allErrors: true, code: { source: true, esm: true } });
  addFormats(ajv);
  const code = standaloneCode(ajv, ajv.compile(schema));
  // The standalone output calls require() for the format checkers; make that an ESM import.
  return `import ajvFormats from "ajv-formats/dist/formats.js";
const formatsModule = ajvFormats;
` +
    code.replaceAll('require("ajv-formats/dist/formats")', "formatsModule");
}

const here = dirname(fileURLToPath(import.meta.url));
if (process.argv[1]?.endsWith("gen-validators.ts")) {
  const schema = JSON.parse(readFileSync(join(here, "..", "..", "schemas", "place-file.v1.schema.json"), "utf8"));
  mkdirSync(join(here, "..", "src", "generated"), { recursive: true });
  writeFileSync(join(here, "..", "src", "generated", "validate-place-file.js"), generatePlaceFileValidator(schema));
}
