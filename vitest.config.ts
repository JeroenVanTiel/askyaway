import { defineConfig } from "vitest/config";

// One run across all workspaces; each workspace keeps its tests next to its code.
export default defineConfig({
  test: {
    include: ["{tools,pipeline,web,packages/*}/**/*.test.ts"],
    exclude: ["**/node_modules/**", "**/dist/**"],
    // The pipeline tests start Miniflare (workerd) and need its timeouts here too, since this root
    // run does not read pipeline/vitest.config.ts. A 5 s default failed on a slow CI runner.
    testTimeout: 30_000,
    hookTimeout: 60_000,
  },
});
