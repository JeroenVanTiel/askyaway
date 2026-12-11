import { describe, expect, it } from "vitest";
import { computeSky, skyFromState, type SkyState } from "@askyaway/sky-model";
import { CARD_TEXT_BANDS, TEXT_SCRIM, TEXT_SCRIM_TOP, renderSkySvg, rng, type SkyView } from "./sky-svg.ts";
import { readdirSync, readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import v3 from "../../../assets/sky/sky.v3.json";

/** A SkyView from the real model at a given sun altitude. */
function view(over: Partial<SkyState> = {}, alt = 40): SkyView {
  const s = skyFromState({ lat: 50, sunAltitude: alt, sunAzimuth: 200, moonAltitude: 30, moonAzimuth: 160, cloudCover: 0, precipMm: 0, snowfallCm: 0, wmoCode: 0, windGustKmh: 0, ...over });
  return {
    gradient: s.gradient, horizon: s.horizon, overlays: s.overlays, weather: s.weather, light: s.light, cloud: s.cloud,
    cloud_grey: s.cloudGrey, fog: s.fog, sun_x: s.sunX, moon_x: s.moonX, sun_altitude_deg: alt, moon_altitude_deg: 30, moon_phase: 0.3,
  };
}
const attr = (svg: string, re: RegExp) => svg.match(re)?.[1];
const layers = (svg: string) => [...svg.matchAll(/data-layer="([^"]+)"/g)].map((m) => m[1]);

describe("renderSkySvg (sky art v3)", () => {
  it("draws the model's gradient and ground colour and names weather, light and land", () => {
    const sky = view({ precipMm: 1, wmoCode: 63 });
    const svg = renderSkySvg(sky, { land: "mountains" });
    sky.gradient.forEach((c, i) => expect(attr(svg, new RegExp(`<stop data-stop="${i}"[^>]*stop-color="([^"]+)"`))).toBe(c));
    expect(attr(svg, /data-horizon fill="([^"]+)"/)).toBe(sky.horizon);
    expect(svg).toContain('data-weather="rain" data-light="day" data-land="mountains"');
  });

  it("is deterministic for a seed and changes with it", () => {
    const sky = view({ cloudCover: 50 });
    expect(renderSkySvg(sky, { seed: 7 })).toBe(renderSkySvg(sky, { seed: 7 }));
    expect(renderSkySvg(sky, { seed: 7 })).not.toBe(renderSkySvg(sky, { seed: 8 }));
  });

  it("uses the mulberry32 generator of sky.js, so iOS can place everything the same way", () => {
    const r = rng(1);
    expect([r(), r(), r()].map((v) => v.toFixed(6))).toEqual(["0.627074", "0.002736", "0.527447"]);
  });

  it("draws the clouds the asset lists for the weather, in one ring for both lanes", () => {
    for (const [weather, over] of [["partly", { cloudCover: 50 }], ["cloudy", { cloudCover: 80 }], ["overcast", { cloudCover: 95 }], ["downpour", { cloudCover: 100, precipMm: 8, wmoCode: 65 }]] as const) {
      const svg = renderSkySvg(view(over));
      const w = (v3.weather as Record<string, { up?: string[]; low?: string[] }>)[weather]!;
      const glides = (svg.match(/data-glide="1"/g) ?? []).length;
      expect(glides, weather).toBe((w.up?.length ?? 0) + (w.low?.length ?? 0));
    }
    expect(renderSkySvg(view())).not.toContain("data-glide");
  });

  it("every cloud shows its laid-out place at the still frame (2.6 s)", () => {
    const svg = renderSkySvg(view({ cloudCover: 80 }));
    for (const m of svg.matchAll(/data-glide="1"[^>]*dur="([\d.]+)s" begin="(-?[\d.]+)s"/g)) {
      expect(Number(m[1]) + Number(m[2])).toBeCloseTo(v3.design.still_s, 1);
    }
  });

  it("hides the sun and moon under rain clouds and the stars in fog", () => {
    expect(layers(renderSkySvg(view()))).toContain("sun");
    expect(layers(renderSkySvg(view({ cloudCover: 60, precipMm: 1, wmoCode: 63 })))).not.toContain("sun");
    expect(layers(renderSkySvg(view({}, -30)))).toEqual(expect.arrayContaining(["stars", "moon"]));
    expect(layers(renderSkySvg(view({ wmoCode: 45 }, -30)))).not.toContain("stars");
  });

  it("puts the sun at sun_x and higher as it climbs", () => {
    const y = (alt: number) => Number(attr(renderSkySvg(view({}, alt)), /data-layer="sun"[^>]*data-y="([\d.]+)"/));
    expect(y(10)).toBeGreaterThan(y(30));
    expect(y(30)).toBeGreaterThan(y(60));
    expect(y(60)).toBe(y(80));
  });

  it("draws rain, snow, hail, bolt and heat only for their weathers", () => {
    expect(renderSkySvg(view({ precipMm: 1, wmoCode: 63 }))).toContain("<line ");
    expect(renderSkySvg(view({ snowfallCm: 1, wmoCode: 73 }))).toMatch(/<circle[^>]*fill="#FFFFFF" opacity="0.88"/);
    expect(renderSkySvg(view({ wmoCode: 96 }))).toContain('attributeName="cy"');
    expect(layers(renderSkySvg(view({ wmoCode: 95, precipMm: 3 })))).toEqual(expect.arrayContaining(["flash", "bolt"]));
    expect(renderSkySvg(view({ tempC: 40 }))).toContain("q 15 -3 30 0");
    expect(renderSkySvg(view())).not.toMatch(/<line |attributeName="cy"|data-layer="bolt"/);
  });

  it("slants rain further in wind and almost sideways in a storm", () => {
    const slant = (svg: string) => {
      const m = svg.match(/<line x1="(-?[\d.]+)" y1="(-?[\d.]+)" x2="(-?[\d.]+)" y2="(-?[\d.]+)"/)!;
      return (Number(m[1]) - Number(m[3])) / (Number(m[4]) - Number(m[2]));
    };
    expect(slant(renderSkySvg(view({ precipMm: 1, wmoCode: 63 })))).toBeCloseTo(0.12, 1);
    expect(slant(renderSkySvg(view({ precipMm: 1, wmoCode: 63, windGustKmh: 60 })))).toBeCloseTo(0.55, 1);
    expect(slant(renderSkySvg(view({ precipMm: 3, wmoCode: 63, windGustKmh: 110 })))).toBeCloseTo(1.1, 1);
    // A thunderstorm with gusts keeps its sky; only its rain slants (decision 9).
    expect(slant(renderSkySvg(view({ precipMm: 3, wmoCode: 95, windGustKmh: 100 })))).toBeCloseTo(0.55, 1);
  });

  it("draws lower clouds in front of mountains and city, solid; behind hills", () => {
    const rainy = view({ precipMm: 1, wmoCode: 63 });
    for (const land of ["mountains", "city"] as const) {
      const svg = renderSkySvg(rainy, { land });
      const l = layers(svg);
      expect(l.indexOf("clouds-front"), land).toBeGreaterThan(l.indexOf("ground"));
      expect(svg.split('data-layer="clouds-front"')[1]!.split("data-layer")[0]).not.toContain("fill-opacity");
    }
    expect(layers(renderSkySvg(rainy))).not.toContain("clouds-front");
  });

  it("lights city windows at night and twilight only", () => {
    const lights = (alt: number) => (renderSkySvg(view({}, alt), { land: "city" }).match(/fill="#FFD98A"/g) ?? []).length;
    expect(lights(-30)).toBe(14);
    expect(lights(0)).toBe(14);
    expect(lights(40)).toBe(0);
  });

  it("keeps the hail and glaze on the ground to hills", () => {
    const resting = (land: "hills" | "city") => (renderSkySvg(view({ wmoCode: 96 }), { land }).split('data-layer="ground-detail"')[1] ?? "").match(/<circle/g)?.length ?? 0;
    expect(resting("hills")).toBe(8);
    expect(resting("city")).toBe(0);
  });

  it("renders real computeSky output", () => {
    const e = computeSky({ lat: 69.6492, lon: 18.9553, time_utc: "2026-06-21T22:00:00Z", cloud_cover: 10, precip_mm: 0, snowfall_cm: 0, wmo_code: 1 });
    const svg = renderSkySvg(e);
    expect(svg).toContain(e.gradient[0]);
    expect(svg).toContain('data-layer="sun"');
  });
});

describe("wide card (time and temperature over the sky, like the UI examples)", () => {
  it("draws a 5:3 sky when asked for the wide shape; the default stays tall (2:3)", () => {
    expect(renderSkySvg(view())).toContain('viewBox="0 0 280 420.0"');
    expect(renderSkySvg(view(), { shape: "wide" })).toContain('viewBox="0 0 280 168.0"');
  });

  it("adds the text scrim on top of everything only when asked", () => {
    expect(renderSkySvg(view(), { shape: "wide" })).not.toContain('data-layer="scrim"');
    expect(layers(renderSkySvg(view(), { shape: "wide", scrim: true })).at(-1)).toBe("scrim");
    const top = renderSkySvg(view(), { shape: "wide", scrim: "top" });
    expect(layers(top).at(-1)).toBe("scrim");
    expect(top.match(/<stop offset="[^"]*" stop-color="#000000"/g)).toHaveLength(TEXT_SCRIM_TOP.length);
    // At least the full scrim's shade where the time sits (top 45%), none from 65% down.
    const alphaAt = (stops: ReadonlyArray<readonly [number, number]>, y: number) => {
      for (let i = 1; i < stops.length; i++) {
        const [y0, a0] = stops[i - 1]!, [y1, a1] = stops[i]!;
        if (y <= y1) return a0 + ((a1 - a0) * (y - y0)) / (y1 - y0);
      }
      return stops.at(-1)![1];
    };
    for (let y = 0; y <= 0.45; y += 0.05) expect(alphaAt(TEXT_SCRIM_TOP, y)).toBeGreaterThanOrEqual(alphaAt(TEXT_SCRIM, y) - 0.002);
    expect(TEXT_SCRIM_TOP.at(-1)).toEqual([0.65, 0]);
  });

  // White text over every fixture sky, with the scrim, measured where each text line sits.
  // WCAG 2.2 AA: 4.5:1 for normal text, 3:1 for large text (the name and the time).
  it("white card text passes WCAG AA contrast on all fixture skies", () => {
    const dir = fileURLToPath(new URL("../../../fixtures/sky/", import.meta.url));
    const lin = (c: number) => ((c /= 255) <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4);
    const rgb = (h: string) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16));
    const lum = (c: number[]) => 0.2126 * lin(c[0]!) + 0.7152 * lin(c[1]!) + 0.0722 * lin(c[2]!);
    const mix = (a: number[], b: number[], t: number) => a.map((v, i) => v * (1 - t) + b[i]! * t);
    const alpha = (y: number) => {
      for (let i = 1; i < TEXT_SCRIM.length; i++) {
        const [y0, a0] = TEXT_SCRIM[i - 1]!;
        const [y1, a1] = TEXT_SCRIM[i]!;
        if (y <= y1) return a0 + ((a1 - a0) * (y - y0)) / (y1 - y0);
      }
      return TEXT_SCRIM.at(-1)![1];
    };
    for (const file of readdirSync(dir).filter((f) => f.endsWith(".json"))) {
      const e = JSON.parse(readFileSync(dir + file, "utf8")).expected;
      const [t, m, l] = (e.gradient as string[]).map(rgb) as [number[], number[], number[]];
      // v3 gradient: stops at 0, 0.55 and 1 of the card height.
      const sky = (y: number) => (y <= 0.55 ? mix(t, m, y / 0.55) : mix(m, l, (y - 0.55) / 0.45));
      for (const [name, [from, to, need]] of Object.entries(CARD_TEXT_BANDS)) {
        for (let y = from; y <= to + 1e-9; y += 0.01) {
          const ratio = 1.05 / (lum(mix(sky(y), [0, 0, 0], alpha(y))) + 0.05);
          expect(ratio, `${file} ${name} at ${y.toFixed(2)}`).toBeGreaterThanOrEqual(need);
        }
      }
    }
  });

  it("the bottom line stays readable even over pure white (fog, snow) thanks to the scrim", () => {
    const [from] = CARD_TEXT_BANDS.line;
    const a = TEXT_SCRIM.find(([y]) => y >= from)![1];
    const v = 255 * (1 - a);
    const l = ((v / 255 + 0.055) / 1.055) ** 2.4;
    expect(1.05 / (l + 0.05)).toBeGreaterThanOrEqual(4.5);
  });
});
