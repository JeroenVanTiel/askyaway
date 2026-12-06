import { defineConfig } from "vitest/config";

// One run across all workspaces; each workspace keeps its tests next to its code.
export default defineConfig({
  test: {
    include: ["{tools,pipeline,web,packages/*}/**/*.test.ts"],
    exclude: ["**/node_modules/**", "**/dist/**"],
  },
});
