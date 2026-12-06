import { readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";

const dir = join(resolve(dirname(fileURLToPath(import.meta.url)), ".."), "fixtures", "place-files");
const load = (name: string) => JSON.parse(readFileSync(join(dir, name), "utf8"));
const DAY_MS = 86400000;

describe("sample place files (T004)", () => {
  it("krakow has snowfall and a Polish public holiday within 60 days", () => {
    const p = load("krakow.json");
    expect(p.city.country).toBe("PL");
    expect(p.city.tz).toBe("Europe/Warsaw");
    expect(p.hourly.some((h: { snowfall_cm?: number }) => (h.snowfall_cm ?? 0) > 0)).toBe(true);
    const limit = Date.parse(p.generated_at) + 60 * DAY_MS;
    const holidays = p.days.filter(
      (d: { kind: string; date: string }) => d.kind === "public_holiday" && Date.parse(d.date) <= limit,
    );
    expect(holidays.length).toBeGreaterThan(0);
  });

  it("tromso has polar night with null sunrise and sunset", () => {
    const p = load("tromso-polar-night.json");
    expect(p.sun).toHaveLength(3);
    for (const s of p.sun) expect(s).toMatchObject({ polar: "night", sunrise: null, sunset: null });
  });

  it("cebu uses Asia/Manila and has normal sunrise/sunset", () => {
    const p = load("cebu.json");
    expect(p.city.tz).toBe("Asia/Manila");
    for (const s of p.sun) expect(s.sunrise && s.sunset).toBeTruthy();
  });

  it("every sample has 48+ hourly entries", () => {
    for (const f of ["cebu.json", "krakow.json", "tromso-polar-night.json"]) {
      expect(load(f).hourly.length).toBeGreaterThanOrEqual(48);
    }
  });
});
