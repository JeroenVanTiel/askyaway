import { defineConfig } from "vitest/config";

// Pipeline tests run in the Node pool. Cloudflare bindings (R2, KV) come from real Miniflare
// instances (test/helpers/bindings.ts) because @cloudflare/vitest-pool-workers does not support
// the vitest major used by this repo. Miniflare starts workerd, so allow a generous timeout.
export default defineConfig({
  test: {
    include: ["test/**/*.test.ts"],
    testTimeout: 30_000,
    hookTimeout: 60_000,
  },
});
