import { describe, expect, it } from "vitest";
import { bodyCentreY, buildSheetSvg, hillSurface, loadClouds, loadFixtures, loadHorizon, renderPng } from "./render-contact-sheet.ts";

describe("sky contact sheet", () => {
  const fixtures = loadFixtures();

  it("loads all 16 fixtures (the 12 of spec 8.4 plus wind, storm and heat)", () => {
    expect(fixtures).toHaveLength(16);
  });

  it("builds one labelled panel per fixture using the fixture gradient", () => {
    const svg = buildSheetSvg(fixtures);
    for (const f of fixtures) {
      expect(svg).toContain(f.name);
      for (const hex of f.expected.gradient) expect(svg).toContain(hex);
      expect(svg).toContain(f.expected.horizon);
    }
  });

  it("cloud asset: every path uses only absolute M, L, C, Z and every layout names a known shape", () => {
    const clouds = loadClouds();
    for (const shape of Object.values(clouds.shapes)) {
      expect(shape.d).toMatch(/^M[\d\s.MLCZ-]*Z$/);
      expect(shape.d).not.toMatch(/[a-z]/);
    }
    for (const layout of Object.values(clouds.layouts)) {
      for (const item of layout) expect(Object.keys(clouds.shapes)).toContain(item.shape);
    }
    expect(Object.keys(clouds.layouts).sort()).toEqual(["clouds_heavy", "clouds_light"]);
  });

  it("cloud layouts stay calm: at most two clouds, clear of the time area (owner, 2026-12-06)", () => {
    const clouds = loadClouds();
    for (const layout of Object.values(clouds.layouts)) {
      expect(layout.length).toBeLessThanOrEqual(2);
      for (const item of layout) {
        // The time sits top-left in every sky panel (UI examples); clouds start right of 30% width.
        expect(item.x).toBeGreaterThanOrEqual(0.3);
        expect(item.x + item.w).toBeLessThanOrEqual(1.0);
      }
    }
  });

  it("wide card layouts keep clouds right of the big time (owner, 2026-12-06: overlay like the examples)", () => {
    const clouds = loadClouds() as ReturnType<typeof loadClouds> & { layouts_wide: typeof clouds.layouts };
    expect(Object.keys(clouds.layouts_wide).sort()).toEqual(["clouds_heavy", "clouds_light"]);
    for (const layout of Object.values(clouds.layouts_wide)) {
      expect(layout.length).toBeLessThanOrEqual(2);
      for (const item of layout) {
        expect(Object.keys(clouds.shapes)).toContain(item.shape);
        expect(item.x).toBeGreaterThanOrEqual(0.5);
        expect(item.x + item.w).toBeLessThanOrEqual(1.0);
      }
    }
  });

  it("draws clouds from the shared asset, never as ellipses", () => {
    const svg = buildSheetSvg(fixtures);
    expect(svg).not.toContain("<ellipse");
    const clouds = loadClouds();
    for (const shape of Object.values(clouds.shapes)) expect(svg).toContain(shape.d);
  });

  it("horizon asset: a convex hill drawn with only absolute M, L, C, Z", () => {
    const h = loadHorizon();
    expect(h.d).toMatch(/^M[\d\s.MLCZ-]*Z$/);
    expect(h.height).toBeGreaterThan(0);
    expect(h.height).toBeLessThan(0.5);
    // Edges sit lower than the middle: first point's y is greater than the curve's control y.
    const nums = h.d.match(/-?\d+(\.\d+)?/g)!.map(Number);
    expect(nums[1]).toBeGreaterThan(nums[3]!);
  });

  it("draws the horizon as the shared curved hill, not a flat band", () => {
    const svg = buildSheetSvg(fixtures);
    const h = loadHorizon();
    for (const f of fixtures) expect(svg).toContain(`d="${h.d}" fill="${f.expected.horizon}"`);
    expect(svg).not.toMatch(/<rect y="\d+(\.\d+)?" width="\d+" height="\d+" fill="#[0-9A-F]{6}"\/>/);
  });

  it("hill surface: 60% of the box at the sides, 15% at the centre (owner, 2026-12-06)", () => {
    expect(hillSurface(0)).toBeCloseTo(0.6, 6);
    expect(hillSurface(1)).toBeCloseTo(0.6, 6);
    expect(hillSurface(0.5)).toBeCloseTo(0.15, 6);
    expect(hillSurface(0.25)).toBeLessThan(0.6);
    expect(hillSurface(0.25)).toBeGreaterThan(0.15);
    expect(hillSurface(0.25)).toBeCloseTo(hillSurface(0.75), 6);
  });

  it("sun and moon altitude is measured from the hill surface at their own x", () => {
    for (const x of [0, 0.25, 0.5, 0.8, 1]) {
      const ground = bodyCentreY(0, x);
      // At 0 degrees the body centre sits on the hill, so half of it shows.
      expect(bodyCentreY(-3, x)).toBe(ground);
      expect(bodyCentreY(10, x)).toBeLessThan(ground);
      expect(bodyCentreY(90, x)).toBeCloseTo(bodyCentreY(90, 0), 6);
    }
    expect(bodyCentreY(0, 0.5)).toBeLessThan(bodyCentreY(0, 0));
  });

  it("places the moon at moon_x, not a fixed spot", () => {
    const sydney = fixtures.find((f) => f.name === "sydney_clear_night_full_moon")!;
    const svg = buildSheetSvg([sydney]);
    expect(sydney.expected.moon_x).not.toBeNull();
    expect(svg).not.toContain('cx="270"');
  });

  it("rasterises to a PNG", () => {
    const png = renderPng(buildSheetSvg(fixtures));
    expect([...png.subarray(0, 8)]).toEqual([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
    expect(png.length).toBeGreaterThan(5000);
  });
});
