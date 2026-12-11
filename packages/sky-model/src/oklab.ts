// OKLab colour maths (Bjorn Ottosson matrices), IEEE double precision, no dependencies.
// Rounding and clamping follow decision 6 in docs/sky-model.md.

export interface Oklab {
  L: number;
  a: number;
  b: number;
}

const srgbToLinear = (c: number): number => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4);
// Values at or below the threshold (including negatives from out-of-gamut colours) are linear.
const linearToSrgb = (x: number): number => (x <= 0.0031308 ? 12.92 * x : 1.055 * x ** (1 / 2.4) - 0.055);

export const roundHalfUp = (v: number): number => Math.floor(v + 0.5);

/** Clamp a 0-1 channel then round_half_up(v * 255). */
export const toByte = (v: number): number => roundHalfUp(Math.min(1, Math.max(0, v)) * 255);

export function hexToOklab(hex: string): Oklab {
  const r = srgbToLinear(parseInt(hex.slice(1, 3), 16) / 255);
  const g = srgbToLinear(parseInt(hex.slice(3, 5), 16) / 255);
  const b = srgbToLinear(parseInt(hex.slice(5, 7), 16) / 255);
  const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  return {
    L: 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
    a: 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s,
    b: 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s,
  };
}

export function oklabToHex({ L, a, b }: Oklab): string {
  const l = (L + 0.3963377774 * a + 0.2158037573 * b) ** 3;
  const m = (L - 0.1055613458 * a - 0.0638541728 * b) ** 3;
  const s = (L - 0.0894841775 * a - 1.291485548 * b) ** 3;
  const lin = [
    4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
    -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
    -0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s,
  ];
  return "#" + lin.map((x) => toByte(linearToSrgb(x)).toString(16).padStart(2, "0")).join("").toUpperCase();
}

export const lerpOklab = (p: Oklab, q: Oklab, t: number): Oklab => ({
  L: p.L + t * (q.L - p.L),
  a: p.a + t * (q.a - p.a),
  b: p.b + t * (q.b - p.b),
});

/** Multiply OKLCH chroma by 1 - amount (default 0.55; hue unchanged): scaling a and b by the same factor. */
export const desaturate = (c: Oklab, amount = 0.45): Oklab => ({ L: c.L, a: c.a * (1 - amount), b: c.b * (1 - amount) });
/** Multiply OKLab L by 1 - amount (default 0.85). */
export const darken = (c: Oklab, amount = 0.15): Oklab => ({ L: c.L * (1 - amount), a: c.a, b: c.b });
/** Multiply OKLab L by 1.10, clamped to 1. */
export const lighten = (c: Oklab): Oklab => ({ L: Math.min(1, c.L * 1.1), a: c.a, b: c.b });
