import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { createBindings, type TestBindings } from "./helpers/bindings.ts";

const pipelineDir = join(dirname(fileURLToPath(import.meta.url)), "..");
const wranglerToml = readFileSync(join(pipelineDir, "wrangler.toml"), "utf8");

describe("Miniflare harness", () => {
  let b: TestBindings;
  beforeAll(async () => {
    b = await createBindings();
  });
  afterAll(async () => {
    await b.dispose();
  });

  it("provides a working R2 bucket", async () => {
    await b.env.PLACES.put("places/1.json", "{}");
    const obj = await b.env.PLACES.get("places/1.json");
    expect(await obj?.text()).toBe("{}");
  });

  it("provides a working KV namespace", async () => {
    await b.env.REGISTRY.put("req:1", "2026-12-06");
    expect(await b.env.REGISTRY.get("req:1")).toBe("2026-12-06");
  });

  it("records messages sent to the queue", async () => {
    await b.env.REBUILD_QUEUE.send({ city_id: "1" });
    expect(b.queued).toEqual([{ city_id: "1" }]);
  });
});

describe("wrangler.toml", () => {
  it("declares the R2, KV and Queue bindings", () => {
    expect(wranglerToml).toMatch(/binding = "PLACES"/);
    expect(wranglerToml).toMatch(/binding = "REGISTRY"/);
    expect(wranglerToml).toMatch(/binding = "REBUILD_QUEUE"/);
  });

  it("names secrets only in comments, never with a value", () => {
    for (const name of ["OPEN_METEO_KEY", "FCM_SERVICE_ACCOUNT"]) {
      const lines = wranglerToml.split("\n").filter((l) => l.includes(name));
      expect(lines.length, name).toBeGreaterThan(0);
      for (const line of lines) expect(line.trim().startsWith("#"), line).toBe(true);
    }
  });

  it("uses the app's contact page, not a personal contact, in the MET User-Agent", () => {
    const m = /MET_USER_AGENT = "([^"]+)"/.exec(wranglerToml);
    expect(m?.[1]).toBe("ASkyAway/0.1 (+https://askyaway.app/contact)");
    expect(m?.[1]).not.toMatch(/@/);
  });
});
