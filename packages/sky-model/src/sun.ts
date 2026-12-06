// NOAA solar position (General Solar Position Calculations) in IEEE double precision.
// Pure functions, no dependencies. Altitude includes the NOAA atmospheric refraction correction.
// Sunrise/sunset use zenith 90.833 degrees. See docs/sky-model.md.

const RAD = Math.PI / 180;
const DEG = 180 / Math.PI;
const MS_PER_DAY = 86_400_000;
const UNIX_EPOCH_JD = 2440587.5;

export interface SunPosition {
  /** Degrees above the horizon, refraction-corrected. */
  altitude: number;
  /** Degrees clockwise from north, [0, 360). */
  azimuth: number;
}

export interface SunEvents {
  /** Unix ms, or null during polar day or polar night. */
  sunrise: number | null;
  sunset: number | null;
  polar: "day" | "night" | null;
}

const julianCentury = (timeMs: number): number => (timeMs / MS_PER_DAY + UNIX_EPOCH_JD - 2451545) / 36525;

interface SolarCoords {
  /** Declination, degrees. */
  decl: number;
  /** Equation of time, minutes. */
  eqTime: number;
  /** Apparent longitude, degrees [0, 360). */
  appLong: number;
}

function solarCoords(t: number): SolarCoords {
  const geomMeanLong = (280.46646 + t * (36000.76983 + t * 0.0003032)) % 360;
  const geomMeanAnom = 357.52911 + t * (35999.05029 - 0.0001537 * t);
  const eccent = 0.016708634 - t * (0.000042037 + 0.0000001267 * t);
  const m = geomMeanAnom * RAD;
  const eqCenter =
    Math.sin(m) * (1.914602 - t * (0.004817 + 0.000014 * t)) +
    Math.sin(2 * m) * (0.019993 - 0.000101 * t) +
    Math.sin(3 * m) * 0.000289;
  const trueLong = geomMeanLong + eqCenter;
  const omega = 125.04 - 1934.136 * t;
  const appLong = trueLong - 0.00569 - 0.00478 * Math.sin(omega * RAD);
  const meanObliq = 23 + (26 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60) / 60;
  const obliqCorr = meanObliq + 0.00256 * Math.cos(omega * RAD);
  const decl = Math.asin(Math.sin(obliqCorr * RAD) * Math.sin(appLong * RAD)) * DEG;
  const y = Math.tan((obliqCorr * RAD) / 2) ** 2;
  const l0 = geomMeanLong * RAD;
  const eqTime =
    4 *
    DEG *
    (y * Math.sin(2 * l0) -
      2 * eccent * Math.sin(m) +
      4 * eccent * y * Math.sin(m) * Math.cos(2 * l0) -
      0.5 * y * y * Math.sin(4 * l0) -
      1.25 * eccent * eccent * Math.sin(2 * m));
  return { decl, eqTime, appLong: ((appLong % 360) + 360) % 360 };
}

/** NOAA refraction correction in degrees for a geometric elevation in degrees. */
function refraction(elevation: number): number {
  if (elevation > 85) return 0;
  const te = Math.tan(elevation * RAD);
  let arcsec: number;
  if (elevation > 5) {
    arcsec = 58.1 / te - 0.07 / te ** 3 + 0.000086 / te ** 5;
  } else if (elevation > -0.575) {
    arcsec = 1735 + elevation * (-518.2 + elevation * (103.4 + elevation * (-12.79 + elevation * 0.711)));
  } else {
    arcsec = -20.772 / te;
  }
  return arcsec / 3600;
}

/** Apparent ecliptic longitude of the Sun in degrees [0, 360). Used for the moon phase. */
export function sunApparentLongitude(timeMs: number): number {
  return solarCoords(julianCentury(timeMs)).appLong;
}

export function sunPosition(lat: number, lon: number, timeMs: number): SunPosition {
  const { decl, eqTime } = solarCoords(julianCentury(timeMs));
  const minutesUtc = (((timeMs % MS_PER_DAY) + MS_PER_DAY) % MS_PER_DAY) / 60_000;
  const trueSolarTime = (((minutesUtc + eqTime + 4 * lon) % 1440) + 1440) % 1440;
  let hourAngle = trueSolarTime / 4 - 180;
  if (hourAngle < -180) hourAngle += 360;
  const latR = lat * RAD;
  const declR = decl * RAD;
  const cosZenith = Math.min(
    1,
    Math.max(-1, Math.sin(latR) * Math.sin(declR) + Math.cos(latR) * Math.cos(declR) * Math.cos(hourAngle * RAD)),
  );
  const zenith = Math.acos(cosZenith) * DEG;
  const elevation = 90 - zenith;
  const altitude = elevation + refraction(elevation);

  const sinZ = Math.sin(zenith * RAD);
  let azimuth: number;
  if (sinZ < 1e-9) {
    azimuth = lat >= 0 ? 180 : 0; // sun at zenith/nadir: azimuth undefined, pick a fixed value
  } else {
    const cosAz = Math.min(1, Math.max(-1, (Math.sin(latR) * cosZenith - Math.sin(declR)) / (Math.cos(latR) * sinZ)));
    const base = Math.acos(cosAz) * DEG;
    azimuth = hourAngle > 0 ? (base + 180) % 360 : (540 - base) % 360;
  }
  return { altitude, azimuth };
}

/**
 * Sunrise and sunset (zenith 90.833) of the local mean solar day containing timeMs, i.e. the day
 * whose midnight is lon/15 hours from UTC midnight. Two refinement passes put the Sun's
 * declination and the equation of time at the event itself.
 */
export function sunEvents(lat: number, lon: number, timeMs: number): SunEvents {
  const day = Math.floor(timeMs / MS_PER_DAY + lon / 360);
  const noonMs = (day + 0.5 - lon / 360) * MS_PER_DAY;
  const latR = lat * RAD;
  const cosZenithEvent = Math.cos(90.833 * RAD);

  let riseMs = noonMs;
  let setMs = noonMs;
  let hourAngleDeg = 0;
  for (let pass = 0; pass < 3; pass++) {
    const rise = solarCoords(julianCentury(riseMs));
    const set = solarCoords(julianCentury(setMs));
    const cosHa = (decl: number) =>
      cosZenithEvent / (Math.cos(latR) * Math.cos(decl * RAD)) - Math.tan(latR) * Math.tan(decl * RAD);
    const cosRise = cosHa(rise.decl);
    const cosSet = cosHa(set.decl);
    if (cosRise > 1 || cosSet > 1) return { sunrise: null, sunset: null, polar: "night" };
    if (cosRise < -1 || cosSet < -1) return { sunrise: null, sunset: null, polar: "day" };
    hourAngleDeg = Math.acos(cosRise) * DEG;
    const riseMin = 720 - 4 * (lon + hourAngleDeg) - rise.eqTime;
    const setHa = Math.acos(cosSet) * DEG;
    const setMin = 720 - 4 * (lon - setHa) - set.eqTime;
    riseMs = day * MS_PER_DAY + riseMin * 60_000;
    setMs = day * MS_PER_DAY + setMin * 60_000;
  }
  return { sunrise: Math.round(riseMs / 1000) * 1000, sunset: Math.round(setMs / 1000) * 1000, polar: null };
}
