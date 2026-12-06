// Moon position and phase: Meeus, Astronomical Algorithms, chapter 47, truncated series.
// Geocentric (no parallax), no refraction, IEEE double precision, no dependencies.
// Terms are [D, M, M', F, coefficient] with coefficients in 1e-6 degrees. Only the terms with
// |coefficient| >= 500 (longitude) and >= 800 (latitude) are kept; the distance series is not
// needed because there is no parallax correction. See docs/sky-model.md.
import { sunApparentLongitude } from "./sun.ts";

const RAD = Math.PI / 180;
const DEG = 180 / Math.PI;
const MS_PER_DAY = 86_400_000;
const UNIX_EPOCH_JD = 2440587.5;

type Term = readonly [number, number, number, number, number];

const LONGITUDE_TERMS: readonly Term[] = [
  [0, 0, 1, 0, 6288774],
  [2, 0, -1, 0, 1274027],
  [2, 0, 0, 0, 658314],
  [0, 0, 2, 0, 213618],
  [0, 1, 0, 0, -185116],
  [0, 0, 0, 2, -114332],
  [2, 0, -2, 0, 58793],
  [2, -1, -1, 0, 57066],
  [2, 0, 1, 0, 53322],
  [2, -1, 0, 0, 45758],
  [0, 1, -1, 0, -40923],
  [1, 0, 0, 0, -34720],
  [0, 1, 1, 0, -30383],
  [2, 0, 0, -2, 15327],
  [0, 0, 1, 2, -12528],
  [0, 0, 1, -2, 10980],
  [4, 0, -1, 0, 10675],
  [0, 0, 3, 0, 10034],
  [4, 0, -2, 0, 8548],
  [2, 1, -1, 0, -7888],
  [2, 1, 0, 0, -6766],
  [1, 0, -1, 0, -5163],
  [1, 1, 0, 0, 4987],
  [2, -1, 1, 0, 4036],
  [2, 0, 2, 0, 3994],
  [4, 0, 0, 0, 3861],
  [2, 0, -3, 0, 3665],
  [0, 1, -2, 0, -2689],
  [2, 0, -1, 2, -2602],
  [2, -1, -2, 0, 2390],
  [1, 0, 1, 0, -2348],
  [2, -2, 0, 0, 2236],
  [0, 1, 2, 0, -2120],
  [0, 2, 0, 0, -2069],
  [2, -2, -1, 0, 2048],
  [2, 0, 1, -2, -1773],
  [2, 0, 0, 2, -1595],
  [4, -1, -1, 0, 1215],
  [0, 0, 2, 2, -1110],
  [3, 0, -1, 0, -892],
  [2, 1, 1, 0, -810],
  [4, -1, -2, 0, 759],
  [0, 2, -1, 0, -713],
  [2, 2, -1, 0, -700],
  [2, 1, -2, 0, 691],
  [2, -1, 0, -2, 596],
  [4, 0, 1, 0, 549],
  [0, 0, 4, 0, 537],
  [4, -1, 0, 0, 520],
];

const LATITUDE_TERMS: readonly Term[] = [
  [0, 0, 0, 1, 5128122],
  [0, 0, 1, 1, 280602],
  [0, 0, 1, -1, 277693],
  [2, 0, 0, -1, 173237],
  [2, 0, -1, 1, 55413],
  [2, 0, -1, -1, 46271],
  [2, 0, 0, 1, 32573],
  [0, 0, 2, 1, 17198],
  [2, 0, 1, -1, 9266],
  [0, 0, 2, -1, 8822],
  [2, -1, 0, -1, 8216],
  [2, 0, -2, -1, 4324],
  [2, 0, 1, 1, 4200],
  [2, 1, 0, -1, -3359],
  [2, -1, -1, 1, 2463],
  [2, -1, 0, 1, 2211],
  [2, -1, -1, -1, 2065],
  [0, 1, -1, -1, -1870],
  [4, 0, -1, -1, 1828],
  [0, 1, 0, 1, -1794],
  [0, 0, 0, 3, -1749],
  [0, 1, -1, 1, -1565],
  [1, 0, 0, 1, -1491],
  [0, 1, 1, 1, -1475],
  [0, 1, 1, -1, -1410],
  [0, 1, 0, -1, -1344],
  [1, 0, 0, -1, -1335],
  [0, 0, 3, 1, 1107],
  [4, 0, 0, -1, 1021],
  [4, 0, -1, 1, 833],
];

const norm360 = (x: number): number => ((x % 360) + 360) % 360;

interface Ecliptic {
  /** Degrees [0, 360), mean equinox of date. */
  lon: number;
  /** Degrees. */
  lat: number;
  /** Julian centuries since J2000 (UT used as the time argument). */
  t: number;
}

function ecliptic(timeMs: number): Ecliptic {
  const jd = timeMs / MS_PER_DAY + UNIX_EPOCH_JD;
  const t = (jd - 2451545) / 36525;
  const t2 = t * t;
  const t3 = t2 * t;
  const t4 = t3 * t;
  const lp = norm360(218.3164477 + 481267.88123421 * t - 0.0015786 * t2 + t3 / 538841 - t4 / 65194000);
  const d = norm360(297.8501921 + 445267.1114034 * t - 0.0018819 * t2 + t3 / 545868 - t4 / 113065000) * RAD;
  const m = norm360(357.5291092 + 35999.0502909 * t - 0.0001536 * t2 + t3 / 24490000) * RAD;
  const mp = norm360(134.9633964 + 477198.8675055 * t + 0.0087414 * t2 + t3 / 69699 - t4 / 14712000) * RAD;
  const f = norm360(93.272095 + 483202.0175233 * t - 0.0036539 * t2 - t3 / 3526000 + t4 / 863310000) * RAD;
  const a1 = norm360(119.75 + 131.849 * t) * RAD;
  const a2 = norm360(53.09 + 479264.29 * t) * RAD;
  const a3 = norm360(313.45 + 481266.484 * t) * RAD;
  const e = 1 - 0.002516 * t - 0.0000074 * t2;

  let sl = 0;
  for (const [cd, cm, cmp, cf, coef] of LONGITUDE_TERMS) {
    const arg = cd * d + cm * m + cmp * mp + cf * f;
    sl += coef * e ** Math.abs(cm) * Math.sin(arg);
  }
  let sb = 0;
  for (const [cd, cm, cmp, cf, coef] of LATITUDE_TERMS) {
    const arg = cd * d + cm * m + cmp * mp + cf * f;
    sb += coef * e ** Math.abs(cm) * Math.sin(arg);
  }
  const lpR = lp * RAD;
  sl += 3958 * Math.sin(a1) + 1962 * Math.sin(lpR - f) + 318 * Math.sin(a2);
  sb +=
    -2235 * Math.sin(lpR) +
    382 * Math.sin(a3) +
    175 * Math.sin(a1 - f) +
    175 * Math.sin(a1 + f) +
    127 * Math.sin(lpR - mp) -
    115 * Math.sin(lpR + mp);

  return { lon: norm360(lp + sl / 1e6), lat: sb / 1e6, t };
}

/** Geocentric ecliptic longitude of the Moon in degrees [0, 360). */
export function moonLongitude(timeMs: number): number {
  return ecliptic(timeMs).lon;
}

/** moon_phase in [0, 1): ((lambda_moon - lambda_sun) mod 360) / 360. 0 = new, 0.5 = full. */
export function moonPhase(timeMs: number): number {
  return norm360(moonLongitude(timeMs) - sunApparentLongitude(timeMs)) / 360;
}

export interface MoonPosition {
  /** Degrees above the horizon, geocentric, no refraction. */
  altitude: number;
  /** Degrees clockwise from north, [0, 360). */
  azimuth: number;
}

export function moonPosition(lat: number, lon: number, timeMs: number): MoonPosition {
  const { lon: lambdaDeg, lat: betaDeg, t } = ecliptic(timeMs);
  const eps = (23.439291 - 0.0130042 * t) * RAD;
  const lambda = lambdaDeg * RAD;
  const beta = betaDeg * RAD;
  const ra = Math.atan2(Math.sin(lambda) * Math.cos(eps) - Math.tan(beta) * Math.sin(eps), Math.cos(lambda));
  const dec = Math.asin(Math.sin(beta) * Math.cos(eps) + Math.cos(beta) * Math.sin(eps) * Math.sin(lambda));

  const jd = timeMs / MS_PER_DAY + UNIX_EPOCH_JD;
  const gmst = norm360(280.46061837 + 360.98564736629 * (jd - 2451545) + 0.000387933 * t * t - (t * t * t) / 38710000);
  const hourAngle = (gmst + lon) * RAD - ra;

  const latR = lat * RAD;
  const sinAlt = Math.sin(latR) * Math.sin(dec) + Math.cos(latR) * Math.cos(dec) * Math.cos(hourAngle);
  const altitude = Math.asin(Math.min(1, Math.max(-1, sinAlt))) * DEG;
  // Azimuth from north, clockwise.
  const azimuth = norm360(
    Math.atan2(Math.sin(hourAngle), Math.cos(hourAngle) * Math.sin(latR) - Math.tan(dec) * Math.cos(latR)) * DEG + 180,
  );
  return { altitude, azimuth };
}
