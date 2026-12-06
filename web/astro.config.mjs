import { defineConfig } from "astro/config";

// Static output for Cloudflare Pages. No server adapter and no UI framework: pages are plain
// Astro components plus small inline scripts where the browser has to do work.
export default defineConfig({
  output: "static",
  trailingSlash: "always",
  build: { format: "directory" },
  devToolbar: { enabled: false },
  telemetry: false,
});
