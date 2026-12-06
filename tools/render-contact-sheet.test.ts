import { describe, expect, it } from "vitest";
import { buildSheetSvg, loadClouds, loadFixtures, renderPng } from "./render-contact-sheet.ts";

describe("sky contact sheet", () => {
  const fixtures = loadFixtures();

  it("loads all 12 fixtures", () => {
    expect(fixtures).toHaveLength(12);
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

  it("draws clouds from the shared asset, never as ellipses", () => {
    const svg = buildSheetSvg(fixtures);
    expect(svg).not.toContain("<ellipse");
    const clouds = loadClouds();
    for (const shape of Object.values(clouds.shapes)) expect(svg).toContain(shape.d);
  });

  it("rasterises to a PNG", () => {
    const png = renderPng(buildSheetSvg(fixtures));
    expect([...png.subarray(0, 8)]).toEqual([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
    expect(png.length).toBeGreaterThan(5000);
  });
});
