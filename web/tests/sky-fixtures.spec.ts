// Visual regression and structure checks for the sky renderer against the shared sky fixtures
// (REQ-SKY-001): the 12 of spec 8.4 plus the wind and storm cases. Each fixture's `expected` block is rendered on /test/sky/<name>/ (test builds only).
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
    sun_x: number | null;
  };
}

const dir = fileURLToPath(new URL("../../fixtures/sky/", import.meta.url));
const fixtures: Fixture[] = readdirSync(dir)
  .filter((f) => f.endsWith(".json"))
  .sort()
  .map((f) => JSON.parse(readFileSync(dir + f, "utf8")) as Fixture);

// Layer order from the visual direction: sky, sun/moon, stars, back clouds, front clouds, gusts
// (wind, storm), precipitation, fog, horizon.
const LAYER_ORDER = ["sky", "sun", "moon", "stars", "clouds-back", "clouds-front", "gusts", "rain", "snow", "fog", "horizon"];

test("there are 15 fixtures (12 from spec 8.4, 3 wind and storm)", () => {
  expect(fixtures).toHaveLength(15);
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

      // Exactly the expected overlays are drawn, no more and no fewer.
      const drawn = await svg.locator("[data-overlay]").evaluateAll((els) => [...new Set(els.map((e) => e.getAttribute("data-overlay")))]);
      expect(drawn.sort()).toEqual([...expected.overlays].sort());

      // Layers appear in the documented order.
      const layers = await svg.locator("[data-layer]").evaluateAll((els) => els.map((e) => e.getAttribute("data-layer")));
      const ranks = layers.map((l) => LAYER_ORDER.indexOf(l ?? ""));
      expect(ranks.every((r) => r >= 0), `unknown layer in ${layers}`).toBe(true);
      expect(ranks).toEqual([...ranks].sort((a, b) => a - b));
      expect(layers[0]).toBe("sky");
      expect(layers.at(-1)).toBe("horizon");

      // The sun sits at sun_x; it is absent when sun_x is null.
      const sun = svg.locator('[data-layer="sun"]');
      if (expected.sun_x === null) {
        await expect(sun).toHaveCount(0);
      } else {
        const x = Number(await sun.getAttribute("data-x"));
        expect(x).toBeCloseTo(expected.sun_x, 3);
      }

      // The moon carries the phase.
      const moon = svg.locator('[data-layer="moon"]');
      if (expected.overlays.includes("moon")) {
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

  test("reduced motion switches every animation off", async ({ browser }) => {
    const context = await browser.newContext({ reducedMotion: "reduce", viewport: { width: 400, height: 600 } });
    const page = await context.newPage();
    await page.goto(`/test/sky/${rainy}/`);
    expect(await page.evaluate(() => document.getAnimations().length)).toBe(0);
    await context.close();
  });

  test("animations run otherwise, and touch only transform and opacity", async ({ browser }) => {
    const context = await browser.newContext({ reducedMotion: "no-preference", viewport: { width: 400, height: 600 } });
    const page = await context.newPage();
    await page.goto(`/test/sky/${rainy}/`);
    const properties = await page.evaluate(() => {
      const props = new Set<string>();
      for (const a of document.getAnimations()) {
        const effect = a.effect as KeyframeEffect | null;
        for (const frame of effect?.getKeyframes() ?? []) {
          for (const key of Object.keys(frame)) props.add(key);
        }
      }
      return { count: document.getAnimations().length, props: [...props] };
    });
    expect(properties.count).toBeGreaterThan(0);
    const allowed = new Set(["transform", "opacity", "offset", "easing", "composite", "computedOffset"]);
    expect(properties.props.filter((p) => !allowed.has(p))).toEqual([]);
    await context.close();
  });
});
