// Visual regression and structure checks for the sky renderer against the shared sky fixtures
// (REQ-SKY-001): the 12 of spec 8.4 plus the wind, storm and heat cases, drawn as sky art v3. Each fixture's `expected` block is rendered on /test/sky/<name>/ (test builds only).
//
// Screenshot baselines live in tests/__screenshots__/<platform>/. They were created on this
// machine's OS and must be re-approved after the product owner signs off the T015 contact sheet.
import { expect, test } from "@playwright/test";
import { readdirSync, readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

interface Fixture {
  name: string;
  expected: {
    moon_phase: number;
    moon_x: number | null;
    gradient: string[];
    horizon: string;
    overlays: string[];
    weather: string;
    light: string;
    sun_x: number | null;
  };
}

const dir = fileURLToPath(new URL("../../fixtures/sky/", import.meta.url));
const fixtures: Fixture[] = readdirSync(dir)
  .filter((f) => f.endsWith(".json"))
  .sort()
  .map((f) => JSON.parse(readFileSync(dir + f, "utf8")) as Fixture);

// Layer order of the v3 renderer (src/lib/sky-svg.ts).
const LAYER_ORDER = ["sky", "stars", "moon", "sun", "fog-back", "precipitation", "clouds", "flash", "ground", "clouds-front", "fog-front", "ground-detail", "bolt", "scrim"];
// Weathers whose clouds or rain cover the sun and moon (assets/sky/sky.v3.json `hide_bodies`).
const HIDE_BODIES = new Set(["overcast", "drizzle", "rain", "downpour", "thunder", "snow", "blizzard", "sleet", "freezing", "hail", "rainwind", "storm"]);

test("there are 16 fixtures (12 from spec 8.4, wind, storm and heat)", () => {
  expect(fixtures).toHaveLength(16);
});

test.describe("renders each fixture's expected output", () => {
  test.use({ viewport: { width: 400, height: 600 }, reducedMotion: "reduce" });

  for (const fixture of fixtures) {
    const { expected } = fixture;

    test(fixture.name, async ({ page }) => {
      await page.goto(`/test/sky/${fixture.name}/`);
      const svg = page.locator("svg[data-sky]");
      await expect(svg).toHaveCount(1);

      // Gradient stops and horizon come straight from computeSky.
      for (const [i, colour] of expected.gradient.entries()) {
        const stop = await svg.locator(`stop[data-stop="${i}"]`).getAttribute("stop-color");
        expect(stop?.toUpperCase(), `gradient stop ${i}`).toBe(colour.toUpperCase());
      }
      const horizon = await svg.locator("[data-horizon]").getAttribute("fill");
      expect(horizon?.toUpperCase()).toBe(expected.horizon.toUpperCase());
      await expect(svg).toHaveAttribute("data-weather", expected.weather);
      await expect(svg).toHaveAttribute("data-light", expected.light);

      // Layers appear in the documented order.
      const layers = await svg.locator("[data-layer]").evaluateAll((els) => els.map((e) => e.getAttribute("data-layer")));
      const ranks = layers.map((l) => LAYER_ORDER.indexOf(l ?? ""));
      expect(ranks.every((r) => r >= 0), `unknown layer in ${layers}`).toBe(true);
      expect(ranks).toEqual([...ranks].sort((a, b) => a - b));
      expect(layers[0]).toBe("sky");

      // The sun sits at sun_x; it is absent when sun_x is null or the weather covers it.
      const sun = svg.locator('[data-layer="sun"]');
      if (expected.sun_x === null || HIDE_BODIES.has(expected.weather)) {
        await expect(sun).toHaveCount(0);
      } else {
        const x = Number(await sun.getAttribute("data-x"));
        expect(x).toBeCloseTo(expected.sun_x, 3);
      }

      // The moon carries the phase.
      const moon = svg.locator('[data-layer="moon"]');
      if (expected.overlays.includes("moon") && !HIDE_BODIES.has(expected.weather)) {
        expect(Number(await moon.getAttribute("data-phase"))).toBeCloseTo(expected.moon_phase, 3);
        expect(Number(await moon.getAttribute("data-x"))).toBeCloseTo(expected.moon_x!, 3);
      } else {
        await expect(moon).toHaveCount(0);
      }

      await expect(page.getByTestId("sky-frame")).toHaveScreenshot(`${fixture.name}.png`);
    });
  }
});

test.describe("motion", () => {
  const rainy = "lagos_heavy_rain_day";

  test("reduced motion holds the still frame", async ({ browser }) => {
    const context = await browser.newContext({ reducedMotion: "reduce", viewport: { width: 400, height: 600 } });
    const page = await context.newPage();
    await page.goto(`/test/sky/${rainy}/`);
    const state = await page.locator("svg[data-sky]").evaluate((svg: SVGSVGElement) => ({ paused: svg.animationsPaused(), t: svg.getCurrentTime() }));
    expect(state.paused).toBe(true);
    expect(state.t).toBeCloseTo(2.6, 1);
    await context.close();
  });

  test("animations run otherwise, and move only transform, opacity and hail height", async ({ browser }) => {
    const context = await browser.newContext({ reducedMotion: "no-preference", viewport: { width: 400, height: 600 } });
    const page = await context.newPage();
    await page.goto(`/test/sky/${rainy}/`);
    const svg = page.locator("svg[data-sky]");
    expect(await svg.evaluate((s: SVGSVGElement) => s.animationsPaused())).toBe(false);
    const attrs = await svg.evaluate((s) => [...new Set([...s.querySelectorAll("animate, animateTransform")].map((a) => a.getAttribute("attributeName")))]);
    expect(attrs.length).toBeGreaterThan(0);
    expect(attrs.filter((a) => !["transform", "opacity", "cy"].includes(a ?? ""))).toEqual([]);
    await context.close();
  });
});
