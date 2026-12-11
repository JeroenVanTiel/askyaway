// Golden sky scenes for the iOS renderer: the web renderer's SVG (web/src/lib/sky-svg.ts) for every
// sky fixture and every weather type across the five landscapes, both card shapes and several seeds.
// The Swift scene builder (ios/SkyAwayCore SkyScene) must produce the same elements, attributes and
// numbers (SkySceneTests).
// Usage:
//   npx tsx tools/gen-sky-scenes.ts           write fixtures/sky-scenes/scenes.v1.json
//   npx tsx tools/gen-sky-scenes.ts --check   fail if the file on disk differs (CI)
import { existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { renderSkySvg, type Land, type SkyOptions, type SkyView } from "../web/src/lib/sky-svg.ts";

const here = dirname(fileURLToPath(import.meta.url));
const LANDS: Land[] = ["hills", "mountains", "coast", "dunes", "city"];
const WEATHERS: SkyView["weather"][] = [
  "clear", "partly", "cloudy", "overcast", "fog", "drizzle", "rain", "downpour", "thunder",
  "snow", "blizzard", "sleet", "freezing", "hail", "windy", "rainwind", "storm", "heat",
];

interface Scene {
  name: string;
  view: SkyView;
  options: Required<Pick<SkyOptions, "shape" | "land" | "seed" | "scrim">>;
  svg: string;
}

function view(expected: Record<string, unknown>): SkyView {
  const keys = ["gradient", "horizon", "overlays", "weather", "light", "cloud", "cloud_grey", "fog",
    "sun_x", "sun_altitude_deg", "moon_altitude_deg", "moon_x", "moon_phase"] as const;
  return Object.fromEntries(keys.map((k) => [k, expected[k]])) as unknown as SkyView;
}

export function buildScenes(): string {
  const dir = join(here, "..", "fixtures", "sky");
  const fixtures = readdirSync(dir).filter((f) => f.endsWith(".json")).sort()
    .map((f) => JSON.parse(readFileSync(join(dir, f), "utf8")) as { name: string; expected: Record<string, unknown> });
  const scenes: Scene[] = [];
  const add = (name: string, v: SkyView, i: number, land: Land, seed: number) => {
    const options = { shape: i % 2 ? "wide" : "tall", land, seed, scrim: i % 2 === 1 } as Scene["options"];
    scenes.push({ name, view: v, options, svg: renderSkySvg(v, options) });
  };
  fixtures.forEach((fx, i) => add(fx.name, view(fx.expected), i, LANDS[i % 5]!, 1 + i * 7919));
  WEATHERS.forEach((weather, j) => {
    const base = fixtures[j % fixtures.length]!;
    add(`${weather}_on_${base.name}`, { ...view(base.expected), weather }, j + 1, LANDS[(j + 2) % 5]!, j + 1);
  });
  // Land-specific details: hail on the coast and on hills, glaze, a bolt over the city, storm over mountains.
  const night = view(fixtures.find((f) => f.name === "cebu_night_rain")!.expected);
  const day = view(fixtures.find((f) => f.name === "amsterdam_overcast_day")!.expected);
  add("hail_coast", { ...day, weather: "hail" }, 0, "coast", 2759794);
  add("hail_hills", { ...day, weather: "hail" }, 1, "hills", 42);
  add("freezing_hills", { ...night, weather: "freezing" }, 0, "hills", 7);
  add("thunder_city_night", { ...night, weather: "thunder" }, 1, "city", 1850147);
  add("storm_mountains", { ...night, weather: "storm" }, 0, "mountains", 3);
  // The top-only text shade (main panel, widgets).
  const golden = view(fixtures.find((f) => f.name === "dubai_golden_hour")!.expected);
  scenes.push({ name: "golden_city_top_scrim", view: golden,
    options: { shape: "wide", land: "city", seed: 292223, scrim: "top" },
    svg: renderSkySvg(golden, { shape: "wide", land: "city", seed: 292223, scrim: "top" }) });
  return JSON.stringify({ v: 1, source: "tools/gen-sky-scenes.ts", scenes }, null, 1) + "\n";
}

const isMain = process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
  const out = join(here, "..", "fixtures", "sky-scenes", "scenes.v1.json");
  const body = buildScenes();
  if (process.argv.includes("--check")) {
    if (!existsSync(out) || readFileSync(out, "utf8") !== body) {
      console.error("FAIL sky scenes out of date. Run: npx tsx tools/gen-sky-scenes.ts");
      process.exit(1);
    }
    console.log("OK: sky scenes are up to date");
  } else {
    mkdirSync(dirname(out), { recursive: true });
    writeFileSync(out, body);
    console.log(`wrote ${JSON.parse(body).scenes.length} sky scenes to ${out}`);
  }
}
