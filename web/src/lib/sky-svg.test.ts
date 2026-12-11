import { describe, expect, it } from "vitest";
import { computeSky } from "@askyaway/sky-model";
import { CARD_TEXT_BANDS, TEXT_SCRIM, renderSkySvg, type SkyView } from "./sky-svg.ts";
import { readdirSync, readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import clouds from "../../../assets/sky/clouds.v1.json";
import horizon from "../../../assets/sky/horizon.v1.json";

const base: SkyView = {
  gradient: ["#4E7DB8", "#7FB0DD", "#B9DDF4"],
  horizon: "#466B69",
  overlays: [],
  sun_x: null,
  sun_altitude_deg: -30,
  moon_altitude_deg: -10,
  moon_x: null,
  moon_phase: 0.25,
};

const attr = (svg: string, re: RegExp) => svg.match(re)?.[1];

describe("renderSkySvg", () => {
  it("draws the three gradient stops and the horizon from the sky output", () => {
    const svg = renderSkySvg(base);
    expect(attr(svg, /<stop data-stop="0"[^>]*stop-color="([^"]+)"/)).toBe("#4E7DB8");
    expect(attr(svg, /<stop data-stop="1"[^>]*stop-color="([^"]+)"/)).toBe("#7FB0DD");
    expect(attr(svg, /<stop data-stop="2"[^>]*stop-color="([^"]+)"/)).toBe("#B9DDF4");
    expect(attr(svg, /data-horizon[^>]*fill="([^"]+)"/)).toBe("#466B69");
  });

  it("draws all 8 overlays in the visual-direction layer order", () => {
    const all: SkyView = {
      ...base,
      sun_x: 0.4,
      moon_x: 0.7,
      sun_altitude_deg: 30,
      overlays: ["sun", "moon", "stars", "clouds_light", "clouds_heavy", "rain", "snow", "fog"],
    };
    const svg = renderSkySvg(all);
    const layers = [...svg.matchAll(/data-layer="([^"]+)"/g)].map((m) => m[1]);
    expect(layers).toEqual(["sky", "sun", "moon", "stars", "clouds-back", "clouds-front", "clouds-back", "clouds-front", "rain", "snow", "fog", "horizon"]);
    const overlays = new Set([...svg.matchAll(/data-overlay="([^"]+)"/g)].map((m) => m[1]));
    expect([...overlays].sort()).toEqual([...all.overlays].sort());
  });

  it("draws nothing for overlays that are not listed", () => {
    expect(renderSkySvg(base)).not.toMatch(/data-overlay/);
  });

  it("places the sun by sun_x and skips it when sun_x is null", () => {
    const sunny: SkyView = { ...base, overlays: ["sun"], sun_x: 0.25, sun_altitude_deg: 40 };
    expect(attr(renderSkySvg(sunny), /data-layer="sun"[^>]*data-x="([^"]+)"/)).toBe("0.25");
    expect(renderSkySvg({ ...sunny, sun_x: null })).not.toMatch(/data-layer="sun"/);
  });

  it("higher sun altitude means a higher sun (smaller y)", () => {
    const y = (alt: number) => Number(attr(renderSkySvg({ ...base, overlays: ["sun"], sun_x: 0.5, sun_altitude_deg: alt }), /data-layer="sun"[^>]*data-y="([^"]+)"/));
    expect(y(60)).toBeLessThan(y(5));
  });

  it("gives the moon its phase and a different shape per phase", () => {
    const moon = (p: number) => renderSkySvg({ ...base, overlays: ["moon"], moon_x: 0.5, moon_altitude_deg: 20, moon_phase: p });
    expect(attr(moon(0.5), /data-layer="moon"[^>]*data-phase="([^"]+)"/)).toBe("0.5");
    const lit = (p: number) => attr(moon(p), /data-moon-lit d="([^"]+)"/);
    expect(new Set([lit(0.1), lit(0.4), lit(0.5), lit(0.6), lit(0.9)]).size).toBe(5);
  });

  it("is deterministic (stars, clouds and rain use a fixed seed)", () => {
    const sky: SkyView = { ...base, overlays: ["stars", "clouds_heavy", "rain", "snow"] };
    expect(renderSkySvg(sky)).toBe(renderSkySvg(sky));
  });

  it("animates only transform and opacity, and only when motion is allowed", () => {
    const svg = renderSkySvg({ ...base, overlays: ["sun", "stars", "clouds_light", "clouds_heavy", "rain", "snow", "fog"], sun_x: 0.5, sun_altitude_deg: 20 });
    const css = attr(svg, /<style>([\s\S]*?)<\/style>/)!;
    const keyframes = [...css.matchAll(/@keyframes [\w-]+\s*\{([\s\S]*?)\}\s*\}/g)];
    expect(keyframes.length).toBeGreaterThan(0);
    for (const [, body] of keyframes) {
      const props = [...body!.matchAll(/([a-z-]+)\s*:/g)].map((m) => m[1]);
      expect(props.filter((p) => p !== "transform" && p !== "opacity")).toEqual([]);
    }
    // Every animation rule sits inside the no-preference media query.
    const outside = css.replace(/@media \(prefers-reduced-motion: no-preference\)\s*\{[\s\S]*\}\s*$/, "");
    expect(outside).not.toMatch(/animation\s*:/);
    expect(css).toMatch(/@media \(prefers-reduced-motion: no-preference\)/);
  });

  it("uses loop durations from the visual direction", () => {
    const svg = renderSkySvg({ ...base, overlays: ["clouds_light", "rain", "snow"] });
    const durations = [...svg.matchAll(/--dur:\s*([\d.]+)s/g)].map((m) => Number(m[1]));
    const cloud = durations.filter((d) => d >= 12 && d <= 22);
    expect(cloud.length).toBeGreaterThan(0);
    expect(svg).toMatch(/data-layer="rain"[^>]*style="--dur: 1\.6s;/);
    expect(svg).toMatch(/data-layer="snow"/);
  });

  it("namespaces ids so several skies can share a page", () => {
    const a = renderSkySvg(base, { id: "a" });
    const b = renderSkySvg(base, { id: "b" });
    expect(a).toContain('id="a-sky-grad"');
    expect(b).toContain('id="b-sky-grad"');
    expect(a).toContain('url(#a-sky-grad)');
  });

  it("exposes an accessible name when given a label, otherwise hides the decoration", () => {
    expect(renderSkySvg(base, { label: 'Cebu "now"' })).toMatch(/role="img" aria-label="Cebu &quot;now&quot;"/);
    expect(renderSkySvg(base)).toMatch(/aria-hidden="true"/);
  });

  describe("sun and moon follow the hill (horizon asset body_placement)", () => {
    const hillTop = 600 - horizon.height * 600;
    // Independent evaluation of the path's cubic: x(t) = px * box_w, then y(t).
    const surface = (px: number) => {
      const [x0, y0, x1, y1, x2, y2, x3, y3] = horizon.d.match(/-?\d+(\.\d+)?/g)!.map(Number) as number[] as [number, number, number, number, number, number, number, number];
      const b = (t: number, a: number, c: number, d: number, e: number) => (1 - t) ** 3 * a + 3 * (1 - t) ** 2 * t * c + 3 * (1 - t) * t ** 2 * d + t ** 3 * e;
      let lo = 0, hi = 1;
      for (let i = 0; i < 60; i++) { const m = (lo + hi) / 2; if (b(m, x0, x1, x2, x3) < px * horizon.box_w) lo = m; else hi = m; }
      return hillTop + (b(lo, y0, y1, y2, y3) / horizon.box_h) * horizon.height * 600;
    };
    const centre = (svg: string, layer: string) => ({
      x: Number(svg.match(new RegExp(`data-layer="${layer}"[^>]*>.*?<circle[^>]*cx="([\\d.]+)"`))![1]),
      y: Number(svg.match(new RegExp(`data-layer="${layer}"[^>]*data-y="([\\d.-]+)"`))![1]),
    });

    it("sits on the hill surface at 0 degrees: at the centre and at both edges", () => {
      for (const sunX of [0, 0.5, 1]) {
        const svg = renderSkySvg({ ...base, overlays: ["sun"], sun_x: sunX, sun_altitude_deg: 0 });
        const c = centre(svg, "sun");
        expect(c.x).toBeCloseTo(40 + sunX * 320, 1);
        expect(c.y).toBeCloseTo(surface(c.x / 400), 1);
      }
      // The hill is lower at the sides than in the middle.
      const y = (x: number) => centre(renderSkySvg({ ...base, overlays: ["sun"], sun_x: x, sun_altitude_deg: 0 }), "sun").y;
      expect(y(0)).toBeGreaterThan(y(0.5));
    });

    it("rises above the hill with altitude and never below the surface for negative altitude", () => {
      const y = (alt: number) => centre(renderSkySvg({ ...base, overlays: ["sun"], sun_x: 0.5, sun_altitude_deg: alt }), "sun").y;
      expect(y(45)).toBeLessThan(y(0));
      expect(y(-20)).toBeCloseTo(y(0), 1);
    });

    it("draws the moon at moon_x, on the hill at 0 degrees", () => {
      const svg = renderSkySvg({ ...base, overlays: ["moon"], moon_x: 0.8, moon_altitude_deg: 0 });
      const c = centre(svg, "moon");
      expect(c.x).toBeCloseTo(40 + 0.8 * 320, 1);
      expect(c.y).toBeCloseTo(surface(c.x / 400), 1);
      expect(svg).toMatch(/data-layer="moon"[^>]*data-x="0.8"/);
      const left = centre(renderSkySvg({ ...base, overlays: ["moon"], moon_x: 0.2, moon_altitude_deg: 30 }), "moon");
      expect(left.x).toBeCloseTo(40 + 0.2 * 320, 1);
    });

    it("skips the moon when moon_x is null", () => {
      expect(renderSkySvg({ ...base, overlays: ["moon"], moon_x: null })).not.toMatch(/data-layer="moon"/);
    });
  });

  describe("horizon comes from the shared asset assets/sky/horizon.v1.json", () => {
    it("draws the curved hill path stretched to the panel, filled with the horizon colour", () => {
      const svg = renderSkySvg(base);
      const m = svg.match(/<path data-horizon transform="translate\(0 ([\d.]+)\) scale\(([\d.]+) ([\d.]+)\)" d="([^"]+)" fill="([^"]+)"\/>/);
      expect(m, "horizon path").not.toBeNull();
      const hillH = horizon.height * 600;
      expect(Number(m![1])).toBeCloseTo(600 - hillH, 1);
      expect(Number(m![2])).toBeCloseTo(400 / horizon.box_w, 3);
      expect(Number(m![3])).toBeCloseTo(hillH / horizon.box_h, 3);
      expect(m![4]).toBe(horizon.d);
      expect(m![5]).toBe(base.horizon);
    });

    it("draws no flat horizon band", () => {
      const svg = renderSkySvg({ ...base, overlays: ["fog", "rain", "snow"] });
      const horizonLayer = svg.match(/<g data-layer="horizon">([\s\S]*?)<\/g>/)![1]!;
      expect(horizonLayer).not.toMatch(/<rect/);
      expect(svg).not.toMatch(/horizon-fade/);
    });

    it("is the last layer, after fog, so a low sun sets behind the hill", () => {
      const svg = renderSkySvg({ ...base, overlays: ["sun", "fog"], sun_x: 0.5, sun_altitude_deg: 2 });
      expect(svg.lastIndexOf('data-layer="horizon"')).toBeGreaterThan(svg.indexOf('data-layer="fog"'));
      expect(svg.indexOf('data-layer="sun"')).toBeLessThan(svg.indexOf('data-layer="horizon"'));
    });
  });

  describe("clouds come from the shared asset assets/sky/clouds.v1.json", () => {
    const SKY_AREA = 600 * (1 - horizon.height) + 0.6 * horizon.height * 600;
    type Item = { shape: string; x: number; y: number; w: number; tone: string; opacity: number };
    const layouts = clouds.layouts as unknown as Record<string, Item[]>;
    const shapes = clouds.shapes as unknown as Record<string, { box_w: number; box_h: number; d: string }>;
    const tones = clouds.tones as unknown as Record<string, { day: number; night: number }>;
    const towardsWhite = (hex: string, t: number) =>
      "#" + [1, 3, 5].map((i) => Math.round(parseInt(hex.slice(i, i + 2), 16) + (255 - parseInt(hex.slice(i, i + 2), 16)) * t).toString(16).padStart(2, "0").toUpperCase()).join("");
    const cloudPaths = (svg: string) =>
      [...svg.matchAll(/<g data-layer="clouds-(?:back|front)"[^>]*>([\s\S]*?)<\/g><\/g>/g)].flatMap((m) =>
        [...m[1]!.matchAll(/<path transform="translate\(([\d.-]+) ([\d.-]+)\) scale\(([\d.]+)\)" d="([^"]+)" fill="([^"]+)" opacity="([\d.]+)"\/>/g)].map((p) => ({
          x: Number(p[1]), y: Number(p[2]), scale: Number(p[3]), d: p[4]!, fill: p[5]!, opacity: Number(p[6]),
        })),
      );

    it("emits no <ellipse> anywhere, even with every overlay on", () => {
      const all: SkyView = { ...base, sun_x: 0.4, moon_x: 0.7, sun_altitude_deg: 30, overlays: ["sun", "moon", "stars", "clouds_light", "clouds_heavy", "rain", "snow", "fog"] };
      expect(renderSkySvg(all)).not.toMatch(/<ellipse/);
      expect(renderSkySvg({ ...base, overlays: ["clouds_heavy"] })).not.toMatch(/<ellipse/);
    });

    for (const kind of ["clouds_light", "clouds_heavy"] as const) {
      it(`${kind} draws each layout entry's shape in listed order, positioned by the layout`, () => {
        const sky: SkyView = { ...base, overlays: [kind], sun_altitude_deg: 30 };
        const drawn = cloudPaths(renderSkySvg(sky));
        const layout = layouts[kind]!;
        expect(drawn).toHaveLength(layout.length);
        layout.forEach((item, i) => {
          const shape = shapes[item.shape]!;
          expect(drawn[i]!.d).toBe(shape.d);
          expect(drawn[i]!.x).toBeCloseTo(item.x * 400, 1);
          expect(drawn[i]!.y).toBeCloseTo(item.y * SKY_AREA, 1);
          expect(drawn[i]!.scale).toBeCloseTo((item.w * 400) / shape.box_w, 3);
          expect(drawn[i]!.opacity).toBe(item.opacity);
        });
      });

      it(`${kind} is tinted from gradient[1] towards white, more by day than by night`, () => {
        const day = cloudPaths(renderSkySvg({ ...base, overlays: [kind], sun_altitude_deg: 30 }));
        const night = cloudPaths(renderSkySvg({ ...base, overlays: [kind], sun_altitude_deg: -30 }));
        layouts[kind]!.forEach((item, i) => {
          expect(day[i]!.fill).toBe(towardsWhite(base.gradient[1], tones[item.tone]!.day));
          expect(night[i]!.fill).toBe(towardsWhite(base.gradient[1], tones[item.tone]!.night));
        });
        expect(day[0]!.fill).not.toBe(night[0]!.fill);
      });

      it(`${kind} splits back to front across the back and front layers`, () => {
        const svg = renderSkySvg({ ...base, overlays: [kind] });
        const counts = [...svg.matchAll(/<g data-layer="clouds-(back|front)"[^>]*>([\s\S]*?)<\/g><\/g>/g)].map((m) => [m[1], (m[2]!.match(/<path/g) ?? []).length]);
        expect(counts.map(([l]) => l)).toEqual(["back", "front"]);
        expect(counts.reduce((n, [, c]) => n + (c as number), 0)).toBe(layouts[kind]!.length);
      });
    }

    it("drifts by at most 3% of the sky width with 16-22 s loops, only when motion is allowed", () => {
      const svg = renderSkySvg({ ...base, overlays: ["clouds_heavy"] });
      const dx = [...svg.matchAll(/--dx: ([\d.]+)px/g)].map((m) => Number(m[1]));
      const dur = [...svg.matchAll(/--dur: ([\d.]+)s/g)].map((m) => Number(m[1]));
      expect(dx.length).toBeGreaterThan(0);
      expect(Math.max(...dx)).toBeLessThanOrEqual(0.03 * 400);
      for (const d of dur) {
        expect(d).toBeGreaterThanOrEqual(16);
        expect(d).toBeLessThanOrEqual(22);
      }
    });
  });

  describe("wind and storm (sky v3 rules, spec 8.3)", () => {
    const rainy: SkyView = { ...base, overlays: ["clouds_heavy", "rain"] };
    const rainLine = (svg: string) => svg.match(/<line x1="([\d.]+)" y1="([\d.]+)" x2="([\d.]+)" y2="([\d.]+)"/)!.slice(1).map(Number);
    const slant = (svg: string) => {
      const [x1, y1, x2, y2] = rainLine(svg);
      return (x1! - x2!) / (y2! - y1!);
    };

    it("draws a gust layer after the clouds and before the rain, tagged with the overlay", () => {
      for (const air of ["wind", "storm"] as const) {
        const svg = renderSkySvg({ ...rainy, overlays: ["clouds_heavy", "rain", air] });
        const layers = [...svg.matchAll(/data-layer="([^"]+)"/g)].map((m) => m[1]);
        expect(layers).toEqual(["sky", "clouds-back", "clouds-front", "gusts", "rain", "horizon"]);
        const overlays = new Set([...svg.matchAll(/data-overlay="([^"]+)"/g)].map((m) => m[1]));
        expect([...overlays].sort()).toEqual(["clouds_heavy", "rain", air].sort());
      }
    });
    it("shows wind on a clear sky too", () => {
      expect(renderSkySvg({ ...base, overlays: ["wind"] })).toMatch(/data-layer="gusts" data-overlay="wind"/);
    });
    it("slants rain further in wind and almost sideways in a storm", () => {
      expect(slant(renderSkySvg(rainy))).toBeCloseTo(3 / 16, 2);
      expect(slant(renderSkySvg({ ...rainy, overlays: [...rainy.overlays, "wind"] }))).toBeCloseTo(0.55, 2);
      expect(slant(renderSkySvg({ ...rainy, overlays: [...rainy.overlays, "storm"] }))).toBeCloseTo(1.1, 2);
    });
    it("calm rain draws exactly as before: straight fall, one tile per row", () => {
      const svg = renderSkySvg(rainy);
      expect(svg).not.toMatch(/--sx:/);
      expect(svg).toMatch(/<use href="#sky-rain" y="-120"\/>/);
    });
    it("slanted rain falls along its slant and covers the width with shifted rows", () => {
      const svg = renderSkySvg({ ...rainy, overlays: [...rainy.overlays, "storm"] });
      expect(svg).toMatch(/data-layer="rain"[^>]*--sx: -132px/);
      const rows = [...svg.matchAll(/<use href="#sky-rain" x="(-?[\d.]+)" y="(-?\d+)"/g)];
      expect(rows.length % 3).toBe(0);
      // Each row starts where the row above ends after one loop: shifted left by slant x tile, modulo the width.
      const firstX = (y: number) => Number(rows.find((m) => Number(m[2]) === y)![1]);
      expect((((firstX(-120) - firstX(0) - 132) % 400) + 400) % 400).toBeCloseTo(0, 1);
    });
    it("stretches wind clouds long and thin, and darkens storm clouds", () => {
      const scales = (svg: string) => [...svg.matchAll(/class="mw-drift"[^>]*><path transform="translate\([^)]*\) scale\(([\d.]+)(?: ([\d.]+))?\)"/g)];
      const calm = scales(renderSkySvg({ ...base, overlays: ["clouds_heavy"] }))[0]!;
      const windy = scales(renderSkySvg({ ...base, overlays: ["clouds_heavy", "wind"] }))[0]!;
      expect(calm[2]).toBeUndefined();
      expect(Number(windy[1]) / Number(calm[1])).toBeCloseTo(1.7, 2);
      expect(Number(windy[2]) / Number(calm[1])).toBeCloseTo(0.7, 2);
      const fill = (svg: string) => attr(svg, /data-overlay="clouds_heavy"><g[^>]*><path[^>]*fill="([^"]+)"/)!;
      const lum = (h: string) => [1, 3, 5].reduce((t, i) => t + parseInt(h.slice(i, i + 2), 16), 0);
      expect(lum(fill(renderSkySvg({ ...base, overlays: ["clouds_heavy", "storm"] })))).toBeLessThan(lum(fill(renderSkySvg({ ...base, overlays: ["clouds_heavy"] }))));
    });
    it("moves clouds faster and further in wind, fastest in a storm; gusts animate transform only", () => {
      const cloudDur = (o: SkyView["overlays"]) => Math.max(...[...renderSkySvg({ ...base, overlays: o }).matchAll(/class="mw-drift" style="--dur: ([\d.]+)s/g)].map((m) => Number(m[1])));
      expect(cloudDur(["clouds_light", "wind"])).toBeLessThan(cloudDur(["clouds_light"]));
      expect(cloudDur(["clouds_heavy", "storm"])).toBeLessThan(cloudDur(["clouds_heavy", "wind"]));
      const css = attr(renderSkySvg({ ...base, overlays: ["storm"] }), /<style>([\s\S]*?)<\/style>/)!;
      expect(css).toMatch(/@keyframes mw-gust\{from\{transform:translateX\(0\)\}to\{transform:translateX\(var\(--gx/);
      expect(css).toMatch(/@media \(prefers-reduced-motion: no-preference\)\{[^@]*\.mw-gust\{animation/);
    });
    it("renders the wind and storm fixtures from computeSky", () => {
      const dir = fileURLToPath(new URL("../../../fixtures/sky/", import.meta.url));
      for (const [name, air] of [["amsterdam_windy_day", "wind"], ["wellington_storm_night", "storm"], ["darwin_thunderstorm_gusts", "wind"]] as const) {
        const f = JSON.parse(readFileSync(dir + name + ".json", "utf8"));
        expect(renderSkySvg(computeSky(f.inputs)), name).toContain(`data-overlay="${air}"`);
      }
    });
  });

  it("renders real computeSky output without duplicating sky logic", () => {
    const e = computeSky({ lat: 69.6492, lon: 18.9553, time_utc: "2026-06-21T22:00:00Z", cloud_cover: 10, precip_mm: 0, snowfall_cm: 0, wmo_code: 1 });
    const svg = renderSkySvg(e);
    expect(svg).toContain(e.gradient[0]);
    expect(svg).toContain('data-overlay="sun"');
  });
});

describe("wide card (time and temperature over the sky, like the UI examples)", () => {
  const all: SkyView = { ...base, sun_x: 0.4, sun_altitude_deg: 30, overlays: ["sun", "clouds_light", "clouds_heavy"] };

  it("draws a 5:3 sky when asked for the wide shape; the default stays tall", () => {
    expect(renderSkySvg(base)).toContain('viewBox="0 0 400 600"');
    expect(renderSkySvg(base, { shape: "wide" })).toContain('viewBox="0 0 600 360"');
  });

  it("uses the wide cloud layouts, all right of half the width", () => {
    const svg = renderSkySvg(all, { shape: "wide" });
    const xs = [...svg.matchAll(/<path transform="translate\(([\d.]+) [\d.]+\) scale/g)].map((m) => Number(m[1]));
    expect(xs.length).toBe(4);
    for (const x of xs) expect(x).toBeGreaterThanOrEqual(300);
  });

  it("adds the text scrim on top of everything only when asked", () => {
    expect(renderSkySvg(all, { shape: "wide" })).not.toContain('data-layer="scrim"');
    const layers = [...renderSkySvg(all, { shape: "wide", scrim: true }).matchAll(/data-layer="([^"]+)"/g)].map((m) => m[1]);
    expect(layers.at(-1)).toBe("scrim");
  });

  // White text over every fixture sky, with the scrim, measured where each text line sits.
  // WCAG 2.2 AA: 4.5:1 for normal text, 3:1 for large text (the name and the time).
  it("white card text passes WCAG AA contrast on all 12 fixture skies", () => {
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
    const horizonY = 0.912; // wide sky: gradient ends where the hill meets the sides
    for (const file of readdirSync(dir).filter((f) => f.endsWith(".json"))) {
      const e = JSON.parse(readFileSync(dir + file, "utf8")).expected;
      const [t, m, l] = (e.gradient as string[]).map(rgb) as [number[], number[], number[]];
      const sky = (y: number) => {
        const g = Math.min(1, y / horizonY);
        return g <= 0.5 ? mix(t, m, g / 0.5) : mix(m, l, (g - 0.5) / 0.5);
      };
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
