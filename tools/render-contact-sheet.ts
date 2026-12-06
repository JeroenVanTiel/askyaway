// Renders a contact sheet of the 12 sky fixtures to docs/qa/sky-contact-sheet.png for the product
// owner's visual review (T015). The panels are a quick QA preview built from each fixture's
// `expected` block, not the production renderers (S07, S09, S10, S14).
// Usage: npx tsx tools/render-contact-sheet.ts
import { mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { Resvg } from "@resvg/resvg-js";

export interface SkyFixtureFile {
  name: string;
  expected: {
    sun_altitude_deg: number;
    moon_altitude_deg: number;
    moon_phase: number;
    moon_x: number | null;
    gradient: string[];
    horizon: string;
    overlays: string[];
    sun_x: number | null;
  };
}

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, "..");

export function loadFixtures(dir = join(root, "fixtures", "sky")): SkyFixtureFile[] {
  return readdirSync(dir)
    .filter((f) => f.endsWith(".json"))
    .sort()
    .map((f) => JSON.parse(readFileSync(join(dir, f), "utf8")) as SkyFixtureFile);
}

export interface CloudAsset {
  shapes: Record<string, { box_w: number; box_h: number; d: string }>;
  layouts: Record<string, { shape: string; x: number; y: number; w: number; tone: string; opacity: number }[]>;
  tones: Record<string, { day: number; night: number } | string>;
}

export function loadClouds(file = join(root, "assets", "sky", "clouds.v1.json")): CloudAsset {
  return JSON.parse(readFileSync(file, "utf8")) as CloudAsset;
}

const CLOUDS = loadClouds();

export interface HorizonAsset { box_w: number; box_h: number; d: string; height: number }

export function loadHorizon(file = join(root, "assets", "sky", "horizon.v1.json")): HorizonAsset {
  return JSON.parse(readFileSync(file, "utf8")) as HorizonAsset;
}

const HORIZON = loadHorizon();

/**
 * Hill surface height at a panel x fraction (0..1), as a fraction of the horizon box height from
 * its top. Follows the asset's first cubic segment (`M x0 y0 C ...`), solved for x by bisection.
 */
export function hillSurface(xFrac: number, h: HorizonAsset = HORIZON): number {
  const n = h.d.match(/-?\d+(\.\d+)?/g)!.map(Number);
  const [x0, y0, x1, y1, x2, y2, x3, y3] = n as [number, number, number, number, number, number, number, number];
  const bez = (t: number, a: number, b: number, c: number, d: number) =>
    (1 - t) ** 3 * a + 3 * (1 - t) ** 2 * t * b + 3 * (1 - t) * t ** 2 * c + t ** 3 * d;
  const target = xFrac * h.box_w;
  let lo = 0;
  let hi = 1;
  for (let i = 0; i < 50; i++) {
    const mid = (lo + hi) / 2;
    if (bez(mid, x0, x1, x2, x3) < target) lo = mid;
    else hi = mid;
  }
  return bez((lo + hi) / 2, y0, y1, y2, y3) / h.box_h;
}

/** Mix a #RRGGBB colour towards white by t (0..1) in sRGB; preview-only, not part of the sky model. */
function towardsWhite(hex: string, t: number): string {
  const c = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16));
  return "#" + c.map((v) => Math.round(v + (255 - v) * t).toString(16).padStart(2, "0").toUpperCase()).join("");
}

function cloudLayer(kind: string, e: SkyFixtureFile["expected"], skyH: number): string {
  const day = e.sun_altitude_deg > 0;
  return CLOUDS.layouts[kind]!
    .map((item) => {
      const shape = CLOUDS.shapes[item.shape]!;
      const tone = CLOUDS.tones[item.tone] as { day: number; night: number };
      const scale = (item.w * PANEL_W) / shape.box_w;
      const fill = towardsWhite(e.gradient[1]!, day ? tone.day : tone.night);
      return (
        `<path transform="translate(${(item.x * PANEL_W).toFixed(1)} ${(item.y * skyH).toFixed(1)}) scale(${scale.toFixed(4)})" ` +
        `d="${shape.d}" fill="${fill}" opacity="${item.opacity}"/>`
      );
    })
    .join("");
}

const COLS = 4;
const PANEL_W = 360;
const SKY_H = 220;
const LABEL_H = 44;
/** Preview zenith line: a body at 90 degrees is drawn with its centre here. */
const ZENITH_Y = 40;

/**
 * Centre y of the sun or moon (horizon.v1.json `body_placement`): altitude is measured from the
 * hill surface at the body's own x, so at 0 degrees it sits half on the hill wherever it is.
 */
export function bodyCentreY(altitudeDeg: number, xFrac: number): number {
  const hillH = HORIZON.height * SKY_H;
  const ground = SKY_H - hillH + hillSurface(xFrac) * hillH;
  return ground - (Math.max(altitudeDeg, 0) / 90) * (ground - ZENITH_Y);
}
const GAP = 16;

/** Deterministic pseudo-random numbers in [0, 1) so the sheet is reproducible. */
function rng(seed: number): () => number {
  let s = seed >>> 0;
  return () => {
    s = (Math.imul(s, 1664525) + 1013904223) >>> 0;
    return s / 4294967296;
  };
}

function seedOf(name: string): number {
  let h = 2166136261;
  for (const ch of name) h = Math.imul(h ^ ch.charCodeAt(0), 16777619);
  return h >>> 0;
}

function panel(f: SkyFixtureFile, x0: number, y0: number): string {
  const e = f.expected;
  // Curved hill (assets/sky/horizon.v1.json): the sky area ends where the hill meets the sides.
  const hillH = HORIZON.height * SKY_H;
  const hillTop = SKY_H - hillH;
  const horizonY = hillTop + 0.6 * hillH;
  const rand = rng(seedOf(f.name));
  const id = f.name;
  const parts: string[] = [];
  parts.push(
    `<defs>` +
      `<linearGradient id="g-${id}" x1="0" y1="0" x2="0" y2="1">` +
      `<stop offset="0" stop-color="${e.gradient[0]}"/><stop offset="0.5" stop-color="${e.gradient[1]}"/>` +
      `<stop offset="1" stop-color="${e.gradient[2]}"/></linearGradient>` +
      `<clipPath id="c-${id}"><rect width="${PANEL_W}" height="${SKY_H}"/></clipPath></defs>`,
  );
  parts.push(`<g clip-path="url(#c-${id})">`);
  parts.push(`<rect width="${PANEL_W}" height="${SKY_H}" fill="url(#g-${id})"/>`);

  if (e.overlays.includes("stars")) {
    for (let i = 0; i < 60; i++) {
      const cx = (rand() * PANEL_W).toFixed(1);
      const cy = (rand() * (horizonY - 10)).toFixed(1);
      parts.push(`<circle cx="${cx}" cy="${cy}" r="${(0.6 + rand() * 0.9).toFixed(2)}" fill="#FFFFFF" opacity="${(0.4 + rand() * 0.5).toFixed(2)}"/>`);
    }
  }
  if (e.overlays.includes("sun") && e.sun_x !== null) {
    const cx = 30 + e.sun_x * (PANEL_W - 60);
    const cy = bodyCentreY(e.sun_altitude_deg, cx / PANEL_W);
    parts.push(`<circle cx="${cx.toFixed(1)}" cy="${cy.toFixed(1)}" r="34" fill="#FFF1B8" opacity="0.28"/>`);
    parts.push(`<circle cx="${cx.toFixed(1)}" cy="${cy.toFixed(1)}" r="16" fill="#FFF6D6"/>`);
  }
  if (e.overlays.includes("moon") && e.moon_x !== null) {
    const cx = 30 + e.moon_x * (PANEL_W - 60);
    const cy = bodyCentreY(e.moon_altitude_deg, cx / PANEL_W);
    // Phase 0.5 is full; the shadow circle slides sideways as the phase moves away from full.
    const shift = (e.moon_phase - 0.5) * 2 * 30;
    parts.push(`<circle cx="${cx.toFixed(1)}" cy="${cy.toFixed(1)}" r="14" fill="#F2F0E4"/>`);
    parts.push(`<circle cx="${(cx + shift).toFixed(1)}" cy="${cy.toFixed(1)}" r="14" fill="${e.gradient[0]}" opacity="${Math.abs(shift) > 1 ? 0.85 : 0}"/>`);
  }
  for (const kind of ["clouds_light", "clouds_heavy"]) {
    if (e.overlays.includes(kind)) parts.push(cloudLayer(kind, e, horizonY));
  }
  if (e.overlays.includes("rain")) {
    for (let i = 0; i < 70; i++) {
      const x = rand() * PANEL_W;
      const y = rand() * horizonY;
      parts.push(`<line x1="${x.toFixed(1)}" y1="${y.toFixed(1)}" x2="${(x - 4).toFixed(1)}" y2="${(y + 14).toFixed(1)}" stroke="#DCE6F2" stroke-width="1" opacity="0.5"/>`);
    }
  }
  if (e.overlays.includes("snow")) {
    for (let i = 0; i < 70; i++) {
      parts.push(`<circle cx="${(rand() * PANEL_W).toFixed(1)}" cy="${(rand() * horizonY).toFixed(1)}" r="${(1 + rand() * 1.6).toFixed(2)}" fill="#FFFFFF" opacity="0.85"/>`);
    }
  }
  if (e.overlays.includes("fog")) {
    parts.push(`<rect y="${horizonY - 70}" width="${PANEL_W}" height="110" fill="#EDEFF2" opacity="0.5"/>`);
  }
  parts.push(
    `<path transform="translate(0 ${hillTop.toFixed(1)}) scale(${(PANEL_W / HORIZON.box_w).toFixed(4)} ${(hillH / HORIZON.box_h).toFixed(4)})" ` +
      `d="${HORIZON.d}" fill="${e.horizon}"/>`,
  );
  parts.push(`</g>`);

  const label = `<text x="8" y="${SKY_H + 18}" font-family="Arial, sans-serif" font-size="14" fill="#F2F2F2">${f.name}</text>` +
    `<text x="8" y="${SKY_H + 36}" font-family="Arial, sans-serif" font-size="11" fill="#A0A7B0">sun ${e.sun_altitude_deg.toFixed(1)} deg | ${e.overlays.join(", ") || "no overlays"}</text>`;
  return `<g transform="translate(${x0} ${y0})">${parts.join("")}${label}</g>`;
}

export function buildSheetSvg(fixtures: SkyFixtureFile[]): string {
  const rows = Math.ceil(fixtures.length / COLS);
  const width = GAP + COLS * (PANEL_W + GAP);
  const height = GAP + rows * (SKY_H + LABEL_H + GAP);
  const panels = fixtures.map((f, i) =>
    panel(f, GAP + (i % COLS) * (PANEL_W + GAP), GAP + Math.floor(i / COLS) * (SKY_H + LABEL_H + GAP)),
  );
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" viewBox="0 0 ${width} ${height}"><rect width="${width}" height="${height}" fill="#14161B"/>${panels.join("")}</svg>`;
}

export function renderPng(svg: string): Uint8Array {
  return new Resvg(svg, { font: { loadSystemFonts: true } }).render().asPng();
}

const isMain = process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
  const out = join(root, "docs", "qa", "sky-contact-sheet.png");
  mkdirSync(dirname(out), { recursive: true });
  const png = renderPng(buildSheetSvg(loadFixtures()));
  writeFileSync(out, png);
  console.log(`wrote ${out} (${png.length} bytes)`);
}
