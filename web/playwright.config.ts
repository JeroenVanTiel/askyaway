import { defineConfig, devices } from "@playwright/test";

const PORT = 4321;

// Baselines are OS-specific (font rendering differs), so the platform is part of the snapshot path.
// CI on another OS needs its own baselines: run `npx playwright test --update-snapshots` there.
export default defineConfig({
  testDir: "./tests",
  snapshotPathTemplate: "{testDir}/__screenshots__/{platform}/{testFilePath}/{arg}{ext}",
  fullyParallel: true,
  ignoreSnapshots: process.env.WEB_SKIP_SNAPSHOTS === "1",
  forbidOnly: !!process.env.CI,
  retries: process.env.CI ? 1 : 0,
  reporter: process.env.CI ? [["github"], ["list"]] : "list",
  use: {
    baseURL: `http://127.0.0.1:${PORT}`,
    ...devices["Desktop Chrome"],
  },
  expect: {
    toHaveScreenshot: { maxDiffPixelRatio: 0.0005, animations: "disabled" },
  },
  // The test build adds the /test/* pages (fixture rendering); the production build does not.
  webServer: {
    command: `npm run build:test && node scripts/serve.mjs --host 127.0.0.1 --port ${PORT}`,
    url: `http://127.0.0.1:${PORT}/en/`,
    reuseExistingServer: !process.env.CI,
    timeout: 180_000,
  },
});
