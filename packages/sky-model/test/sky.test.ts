// Gradient, horizon, modifier and overlay tests (spec 8.2, 8.3; docs/sky-model.md).
// Expected hex colours for interpolated and modified cases were produced by an independent
// scratch implementation of the OKLab maths and checked against the worked examples in
// docs/sky-model.md (e.g. 5 degrees -> #5071A3, rain on #1B63B8 -> #004C9F).
import { readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import Ajv2020 from "ajv/dist/2020.js";
import addFormats from "ajv-formats";
import { describe, expect, it } from "vitest";
import { computeSky, skyFromState, type SkyState } from "../src/index.ts";
import { darken, desaturate, hexToOklab, lighten, oklabToHex, roundHalfUp, toByte } from "../src/oklab.ts";

// Sky art v3 palettes (decision 10). Horizon is the ground colour.
const NIGHT = { stops: ["#0C1127", "#151D3C", "#222B4E"], horizon: "#070A18" };
const TWILIGHT = { stops: ["#5B6A90", "#9D8698", "#BE9B9C"], horizon: "#3E4A63" };
const GOLDEN = { stops: ["#3F5E9C", "#C48A84", "#F3C493"], horizon: "#4B3A44" };
const DAY = { stops: ["#2069BC", "#4A96DD", "#8BC1EC"], horizon: "#2C6A4C" };

function state(over: Partial<SkyState> = {}): SkyState {
  return {
    lat: 50,
    sunAltitude: 30,
    sunAzimuth: 180,
    moonAltitude: -20,
    moonAzimuth: 180,
    cloudCover: 0,
    precipMm: 0,
    snowfallCm: 0,
    wmoCode: 0,
    windGustKmh: 0,
    ...over,
  };
}
const colours = (s: Partial<SkyState>) => {
  const r = skyFromState(state(s));
  return { stops: r.gradient, horizon: r.horizon };
};
const overlays = (s: Partial<SkyState>) => skyFromState(state(s)).overlays;

const weather = (s: Partial<SkyState>) => skyFromState(state(s)).weather;

describe("altitude anchors (decisions 3 and 10)", () => {
  const anchors: Array<[number, { stops: string[]; horizon: string }]> = [
    [-10, NIGHT],
    [0, TWILIGHT],
    [8, GOLDEN],
    [20, DAY],
  ];
  for (const [alt, want] of anchors) {
    it(`exactly ${alt} degrees returns the band colours`, () => {
      expect(colours({ sunAltitude: alt })).toEqual(want);
    });
  }
  it("midway at 4 degrees interpolates in OKLab", () => {
    expect(colours({ sunAltitude: 4 })).toEqual({ stops: ["#4D6496", "#B1888E", "#D8AF99"], horizon: "#454253" });
  });
  it("is flat below -10 degrees", () => {
    expect(colours({ sunAltitude: -10.5 })).toEqual(NIGHT);
    expect(colours({ sunAltitude: -90 })).toEqual(NIGHT);
  });
  it("is flat above 20 degrees", () => {
    expect(colours({ sunAltitude: 20.5 })).toEqual(DAY);
    expect(colours({ sunAltitude: 90 })).toEqual(DAY);
  });
  it("light is the nearest anchor, ties going to the lower one", () => {
    const light = (sunAltitude: number) => skyFromState(state({ sunAltitude })).light;
    expect([-30, -5, -4.9, 4, 4.1, 14, 14.1].map(light)).toEqual(["night", "night", "twilight", "twilight", "golden", "golden", "day"]);
  });
});

describe("weather type (decision 10)", () => {
  it("follows cloud cover when nothing falls", () => {
    expect([0, 29, 30, 69, 70, 89, 90].map((cloudCover) => weather({ cloudCover }))).toEqual(
      ["clear", "clear", "partly", "partly", "cloudy", "cloudy", "overcast"],
    );
  });
  it("rain: drizzle codes, rain, downpour by code or 4 mm, rain with wind", () => {
    expect(weather({ precipMm: 0.3, wmoCode: 53 })).toBe("drizzle");
    expect(weather({ precipMm: 1, wmoCode: 63 })).toBe("rain");
    expect(weather({ precipMm: 1, wmoCode: 65 })).toBe("downpour");
    expect(weather({ precipMm: 1, wmoCode: 82 })).toBe("downpour");
    expect(weather({ precipMm: 4, wmoCode: 63 })).toBe("downpour");
    expect(weather({ precipMm: 1, wmoCode: 63, windGustKmh: 60 })).toBe("rainwind");
    expect(weather({ precipMm: 0.19, wmoCode: 63, cloudCover: 80 })).toBe("cloudy");
  });
  it("snow: sleet with a rain code, blizzard by code or wind", () => {
    expect(weather({ snowfallCm: 1, wmoCode: 73 })).toBe("snow");
    expect(weather({ snowfallCm: 1, precipMm: 2, wmoCode: 63 })).toBe("sleet");
    expect(weather({ snowfallCm: 1, wmoCode: 75 })).toBe("blizzard");
    expect(weather({ snowfallCm: 1, wmoCode: 86 })).toBe("blizzard");
    expect(weather({ snowfallCm: 1, wmoCode: 73, windGustKmh: 50 })).toBe("blizzard");
  });
  it("thunder and hail win over everything, storm next, then freezing rain", () => {
    expect(weather({ wmoCode: 95, windGustKmh: 120, snowfallCm: 1 })).toBe("thunder");
    expect(weather({ wmoCode: 96 })).toBe("hail");
    expect(weather({ wmoCode: 99 })).toBe("hail");
    expect(weather({ wmoCode: 63, precipMm: 3, windGustKmh: 90 })).toBe("storm");
    expect(weather({ wmoCode: 66, precipMm: 1 })).toBe("freezing");
    expect(weather({ wmoCode: 57 })).toBe("freezing");
  });
  it("fog, heat from 35 degrees under less than 70% cloud, wind", () => {
    expect(weather({ wmoCode: 45 })).toBe("fog");
    expect(weather({ tempC: 35 })).toBe("heat");
    expect(weather({ tempC: 34.9 })).toBe("clear");
    expect(weather({ tempC: 40, cloudCover: 70 })).toBe("cloudy");
    expect(weather({ tempC: null })).toBe("clear");
    expect(weather({ windGustKmh: 50 })).toBe("windy");
    expect(weather({ windGustKmh: 50, tempC: 36 })).toBe("heat");
  });
});

describe("weather colours (decision 10)", () => {
  it("clear and partly keep the band colours and the white cloud", () => {
    expect(colours({})).toEqual(DAY);
    const r = skyFromState(state({ cloudCover: 50 }));
    expect([r.gradient, r.horizon, r.cloud, r.cloudGrey, r.fog]).toEqual([DAY.stops, DAY.horizon, "#F7FBFE", "#7F8A9C", "#F4F2F2"]);
  });
  it("rain desaturates and darkens the sky, desaturates the ground and greys the cloud", () => {
    const r = skyFromState(state({ precipMm: 1, wmoCode: 63 }));
    expect([r.gradient, r.horizon, r.cloud]).toEqual([["#355F93", "#5885B2", "#89ABC6"], "#3A6750", "#B5BBC5"]);
  });
  it("fog mixes the fog colour into the sky, most at the bottom", () => {
    expect(colours({ wmoCode: 45 })).toEqual({ stops: ["#6689B7", "#9AB9D8", "#C7D8E8"], horizon: "#38684F" });
  });
  it("heat lightens the middle and warms the bottom", () => {
    expect(colours({ tempC: 38 }).stops).toEqual(["#2069BC", "#62A3E2", "#C7D9E0"]);
  });
  it("snow covers the ground", () => {
    expect(colours({ snowfallCm: 1, wmoCode: 73 }).horizon).toBe("#DCE4EC");
    expect(colours({ sunAltitude: -30, snowfallCm: 1, wmoCode: 73 }).horizon).toBe("#7D86A0");
  });
});

describe("overlays (spec 8.3)", () => {
  it("cloud >= 70 adds clouds_heavy, 30-69 clouds_light, below 30 nothing", () => {
    expect(overlays({ cloudCover: 70 })).toEqual(["clouds_heavy"]);
    expect(overlays({ cloudCover: 69 })).toEqual(["sun", "clouds_light"]);
    expect(overlays({ cloudCover: 30 })).toEqual(["sun", "clouds_light"]);
    expect(overlays({ cloudCover: 29 })).toEqual(["sun"]);
  });
  it("rain from precip 0.2 without snow", () => {
    expect(overlays({ precipMm: 0.2 })).toEqual(["sun", "rain"]);
    expect(overlays({ precipMm: 0.19 })).toEqual(["sun"]);
  });
  it("snow excludes rain", () => {
    expect(overlays({ snowfallCm: 0.01 })).toEqual(["sun", "snow"]);
    expect(overlays({ precipMm: 3, snowfallCm: 2 })).toEqual(["sun", "snow"]);
    expect(overlays({ cloudCover: 90, precipMm: 1 })).toEqual(["clouds_heavy", "rain"]);
  });
  it("wmo 45 and 48 add fog, 46 does not", () => {
    expect(overlays({ wmoCode: 45 })).toEqual(["sun", "fog"]);
    expect(overlays({ wmoCode: 48 })).toEqual(["sun", "fog"]);
    expect(overlays({ wmoCode: 46 })).toEqual(["sun"]);
  });

  describe("stars", () => {
    it("sun below -6 and cloud < 40", () => {
      expect(overlays({ sunAltitude: -6.01, moonAltitude: -5, cloudCover: 39 })).toEqual(["stars", "clouds_light"]);
    });
    it("not at exactly -6", () => {
      expect(overlays({ sunAltitude: -6, moonAltitude: -5 })).toEqual([]);
    });
    it("not at cloud 40", () => {
      expect(overlays({ sunAltitude: -10, moonAltitude: -5, cloudCover: 40 })).toEqual(["clouds_light"]);
    });
  });

  describe("sun and moon", () => {
    it("sun is drawn only above 0 degrees", () => {
      expect(overlays({ sunAltitude: 0.0001 })).toEqual(["sun"]);
      expect(overlays({ sunAltitude: 0, moonAltitude: -1 })).toEqual([]);
    });
    it("moon is added when sun <= 0 and moon altitude > 0", () => {
      expect(overlays({ sunAltitude: 0, moonAltitude: 1 })).toEqual(["moon"]);
      expect(overlays({ sunAltitude: -30, moonAltitude: 0.01, cloudCover: 0 })).toEqual(["moon", "stars"]);
    });
    it("moon is not added at moon altitude 0 or when the sun is up", () => {
      expect(overlays({ sunAltitude: -30, moonAltitude: 0, cloudCover: 100 })).toEqual(["clouds_heavy"]);
      expect(overlays({ sunAltitude: 1, moonAltitude: 40 })).toEqual(["sun"]);
    });
    it("heavy cloud (>= 70) hides the sun and sets sun_x to null (decision 7)", () => {
      expect(overlays({ cloudCover: 70 })).toEqual(["clouds_heavy"]);
      expect(skyFromState(state({ cloudCover: 70 })).sunX).toBeNull();
      expect(overlays({ cloudCover: 69 })).toContain("sun");
      expect(skyFromState(state({ cloudCover: 69 })).sunX).not.toBeNull();
    });
    it("heavy cloud (>= 70) hides the moon; stars stay off (decision 7)", () => {
      expect(overlays({ sunAltitude: -30, moonAltitude: 20, cloudCover: 70 })).toEqual(["clouds_heavy"]);
      expect(overlays({ sunAltitude: -30, moonAltitude: 20, cloudCover: 69 })).toEqual(["moon", "clouds_light"]);
    });
    it("heavy cloud changes overlays only, not colours", () => {
      expect(colours({ cloudCover: 70, sunAltitude: 30 })).toEqual(colours({ cloudCover: 70, sunAltitude: 30, moonAltitude: 50 }));
    });
  });

  it("overlays are sorted in contract order", () => {
    expect(overlays({ sunAltitude: -30, moonAltitude: 10, cloudCover: 10, wmoCode: 45, precipMm: 1 })).toEqual([
      "moon",
      "stars",
      "rain",
      "fog",
    ]);
    expect(overlays({ cloudCover: 50, snowfallCm: 1, wmoCode: 48 })).toEqual(["sun", "clouds_light", "snow", "fog"]);
  });
});

describe("wind and storm (spec 8.3, decision 9)", () => {
  it("gusts below 50 km/h add nothing; 50 up to 90 add wind and change no colours", () => {
    expect(overlays({ windGustKmh: 49.9 })).toEqual(["sun"]);
    expect(overlays({ windGustKmh: 50 })).toEqual(["sun", "wind"]);
    expect(overlays({ windGustKmh: 89.9, cloudCover: 50 })).toEqual(["sun", "clouds_light", "wind"]);
    expect(colours({ windGustKmh: 60 })).toEqual(colours({}));
  });
  it("gusts of 90 km/h or more add storm and clouds_heavy, never wind", () => {
    expect(overlays({ windGustKmh: 90 })).toEqual(["clouds_heavy", "storm"]);
    expect(overlays({ windGustKmh: 130, precipMm: 4, cloudCover: 90 })).toEqual(["clouds_heavy", "rain", "storm"]);
  });
  it("storm clouds replace light clouds", () => {
    expect(overlays({ windGustKmh: 95, cloudCover: 50 })).toEqual(["clouds_heavy", "storm"]);
  });
  it("storm hides the sun, the moon and the stars", () => {
    expect(skyFromState(state({ windGustKmh: 90 })).sunX).toBeNull();
    const night = { sunAltitude: -30, moonAltitude: 30, cloudCover: 0, windGustKmh: 100 };
    expect(overlays(night)).toEqual(["clouds_heavy", "storm"]);
    expect(skyFromState(state(night)).moonX).toBeNull();
  });
  it("storm has its own dark colours, whatever the cloud cover and rain", () => {
    expect(colours({ windGustKmh: 120 })).toEqual(colours({ windGustKmh: 120, cloudCover: 90, precipMm: 1 }));
    expect(colours({ windGustKmh: 120 })).not.toEqual(colours({}));
  });
  it("a thunderstorm (WMO 95-99) wins: storm gusts only add wind", () => {
    for (const wmoCode of [95, 96, 99]) {
      expect(overlays({ wmoCode, windGustKmh: 120, cloudCover: 90, precipMm: 5 })).toEqual(["clouds_heavy", "rain", "wind"]);
    }
    expect(overlays({ wmoCode: 95, windGustKmh: 60, cloudCover: 90 })).toEqual(["clouds_heavy", "wind"]);
    expect(overlays({ wmoCode: 95, windGustKmh: 40, cloudCover: 90 })).toEqual(["clouds_heavy"]);
    expect(overlays({ wmoCode: 94, windGustKmh: 120 })).toEqual(["clouds_heavy", "storm"]);
  });
  it("computeSky treats a missing wind_gust_kmh as calm", () => {
    const base = { lat: 52.37, lon: 4.9, time_utc: "2026-10-15T11:30:00Z", cloud_cover: 10, precip_mm: 0, snowfall_cm: 0, wmo_code: 1 };
    expect(computeSky(base)).toEqual(computeSky({ ...base, wind_gust_kmh: 0 }));
    expect(computeSky({ ...base, wind_gust_kmh: 70 }).overlays).toEqual(["sun", "wind"]);
    expect(computeSky({ ...base, wind_gust_kmh: 90 }).overlays).toEqual(["clouds_heavy", "storm"]);
  });
});

describe("colour operations", () => {
  it("rain darkening worked example: #1B63B8 -> #004C9F (L x 0.85)", () => {
    const c = hexToOklab("#1B63B8");
    expect(c.L).toBeCloseTo(0.5044, 4);
    expect(oklabToHex(darken(c))).toBe("#004C9F");
  });
  it("desaturate multiplies chroma by 0.55 and keeps hue", () => {
    const c = hexToOklab("#1B63B8");
    const d = desaturate(c);
    expect(Math.hypot(d.a, d.b)).toBeCloseTo(Math.hypot(c.a, c.b) * 0.55, 12);
    expect(Math.atan2(d.b, d.a)).toBeCloseTo(Math.atan2(c.b, c.a), 12);
    expect(d.L).toBe(c.L);
  });
  it("lighten multiplies L by 1.10 and clamps to 1", () => {
    expect(lighten({ L: 0.5, a: 0.1, b: -0.1 }).L).toBeCloseTo(0.55, 12);
    expect(lighten({ L: 0.95, a: 0.1, b: -0.1 }).L).toBe(1);
  });
  it("hex round-trips through OKLab for every band stop", () => {
    for (const band of [NIGHT, TWILIGHT, GOLDEN, DAY]) {
      for (const h of [...band.stops, band.horizon]) expect(oklabToHex(hexToOklab(h))).toBe(h);
    }
  });
  it("round_half_up rounds .5 up, not to even", () => {
    expect(roundHalfUp(0.5)).toBe(1);
    expect(roundHalfUp(2.5)).toBe(3);
    expect(roundHalfUp(126.5)).toBe(127);
    expect(roundHalfUp(2.49)).toBe(2);
  });
  it("toByte clamps to 0-255 before rounding", () => {
    expect(toByte(-0.3)).toBe(0);
    expect(toByte(1.7)).toBe(255);
    expect(toByte(0.5)).toBe(128);
  });
  it("hex is uppercase 7 chars", () => {
    expect(oklabToHex({ L: 0.9, a: 0.01, b: 0.01 })).toMatch(/^#[0-9A-F]{6}$/);
  });
});

describe("sun_x (decision 4)", () => {
  const x = (lat: number, az: number, alt = 30) => skyFromState(state({ lat, sunAzimuth: az, sunAltitude: alt })).sunX;
  it("northern hemisphere: facing south", () => {
    expect(x(50, 180)).toBe(0.5);
    expect(x(50, 90)).toBe(0);
    expect(x(50, 270)).toBe(1);
    expect(x(50, 135)).toBe(0.25);
    expect(x(0, 180)).toBe(0.5);
  });
  it("northern hemisphere clamps outside 90..270", () => {
    expect(x(50, 45)).toBe(0);
    expect(x(50, 300)).toBe(1);
    expect(x(50, 0)).toBe(0);
  });
  it("southern hemisphere: facing north", () => {
    expect(x(-33, 0)).toBe(0.5);
    expect(x(-33, 270)).toBe(0);
    expect(x(-33, 90)).toBe(1);
    expect(x(-33, 45)).toBe(0.75);
    expect(x(-33, 315)).toBe(0.25);
  });
  it("southern hemisphere clamps outside 270..90", () => {
    expect(x(-33, 180)).toBe(1);
    expect(x(-33, 200)).toBe(1);
    expect(x(-33, 250)).toBe(1);
  });
  it("is null when the sun is not drawn", () => {
    expect(x(50, 180, 0)).toBeNull();
    expect(x(50, 180, -10)).toBeNull();
  });
});

describe("moon_x (same mapping as sun_x)", () => {
  const x = (lat: number, az: number, over: Partial<SkyState> = {}) =>
    skyFromState(state({ lat, sunAltitude: -30, moonAltitude: 30, moonAzimuth: az, ...over })).moonX;
  it("maps the moon azimuth like the sun, hemisphere-aware", () => {
    expect(x(50, 180)).toBe(0.5);
    expect(x(50, 90)).toBe(0);
    expect(x(50, 270)).toBe(1);
    expect(x(50, 30)).toBe(0);
    expect(x(-33, 0)).toBe(0.5);
    expect(x(-33, 45)).toBe(0.75);
  });
  it("is null when the moon is not drawn", () => {
    expect(x(50, 180, { moonAltitude: 0 })).toBeNull();
    expect(x(50, 180, { sunAltitude: 5 })).toBeNull();
    expect(x(50, 180, { cloudCover: 70 })).toBeNull();
  });
});

describe("computeSky", () => {
  const schema = JSON.parse(
    readFileSync(join(resolve(dirname(fileURLToPath(import.meta.url)), "..", "..", ".."), "schemas", "sky-fixture.v1.schema.json"), "utf8"),
  );
  const ajv = new Ajv2020({ allErrors: true });
  addFormats(ajv);
  const validate = ajv.compile(schema);

  const input = {
    lat: 10.3157,
    lon: 123.8854,
    time_utc: "2026-11-29T15:40:00Z",
    cloud_cover: 90,
    precip_mm: 2.4,
    snowfall_cm: 0,
    wmo_code: 63,
  };

  it("output shape equals sky-fixture.v1 expected", () => {
    const expected = computeSky(input);
    const fixture = {
      v: 1,
      name: "x",
      inputs: input,
      expected,
      tolerance: { angle_deg: 0.05, colour_channel: 1, minutes: 2 },
    };
    expect(validate(fixture), JSON.stringify(validate.errors)).toBe(true);
    expect(Object.keys(expected).sort()).toEqual(
      ["cloud", "cloud_grey", "fog", "gradient", "horizon", "light", "moon_altitude_deg", "moon_azimuth_deg", "moon_phase", "moon_x", "overlays", "sun_altitude_deg", "sun_azimuth_deg", "sun_x", "sunrise_utc", "sunset_utc", "weather"].sort(),
    );
  });

  it("Cebu at night in heavy rain", () => {
    const r = computeSky(input);
    expect(r.sun_altitude_deg).toBeCloseTo(-78.63, 1);
    expect(r.sun_x).toBeNull();
    expect(r.overlays).toContain("rain");
    expect(r.overlays).toContain("clouds_heavy");
    expect(r.overlays).not.toContain("stars");
    expect(r.gradient).toHaveLength(3);
    expect(r.sunrise_utc).toMatch(/^2026-11-28T21:4\d:\d\dZ$/); // 05:45 local on the 29th
  });

  it("Krakow at midday in June has the sun drawn at a mapped x", () => {
    const r = computeSky({ ...input, lat: 50.0647, lon: 19.945, time_utc: "2026-06-21T10:30:00Z", cloud_cover: 0, precip_mm: 0, wmo_code: 0 });
    expect(r.overlays).toEqual(["sun"]);
    expect(r.sun_altitude_deg).toBeGreaterThan(55);
    expect(r.sun_x).toBeGreaterThan(0.4);
    expect(r.sun_x).toBeLessThan(0.7);
    expect(r.gradient).toEqual(DAY.stops);
  });

  it("is deterministic", () => {
    expect(JSON.stringify(computeSky(input))).toBe(JSON.stringify(computeSky({ ...input })));
  });

  it("rounds angles and phase to 4 decimals", () => {
    const r = computeSky(input);
    for (const v of [r.sun_altitude_deg, r.sun_azimuth_deg, r.moon_altitude_deg, r.moon_azimuth_deg, r.moon_phase]) {
      expect(Math.abs(v * 1e4 - Math.round(v * 1e4))).toBeLessThan(1e-6);
    }
  });

  it("polar night gives null sunrise/sunset", () => {
    const r = computeSky({ ...input, lat: 69.6492, lon: 18.9553, time_utc: "2026-12-21T12:00:00Z", cloud_cover: 0, precip_mm: 0, wmo_code: 0 });
    expect(r.sunrise_utc).toBeNull();
    expect(r.sunset_utc).toBeNull();
  });

  it("rejects an unparseable time", () => {
    expect(() => computeSky({ ...input, time_utc: "not a date" })).toThrow();
  });
});
