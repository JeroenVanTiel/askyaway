import type { Page } from "@playwright/test";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

/** Data host used when PUBLIC_DATA_BASE_URL is not set (see src/lib/config.ts). */
export const DATA_HOST = new URL(process.env.PUBLIC_DATA_BASE_URL ?? "https://data.example.invalid").host;

export const fixturePath = (rel: string): string => fileURLToPath(new URL(`../../fixtures/${rel}`, import.meta.url));

/** Maps a GeoNames id to the sample place file that stands in for it in tests. */
export const PLACE_FIXTURES: Record<string, string> = {
  "1717512": "place-files/cebu.json", // Cebu City
  "3094802": "place-files/krakow.json", // Krakow
  "3133895": "place-files/tromso-polar-night.json", // Tromso
};

/**
 * Answers place-file requests (`/v1/places/<id>.json` on any host) from /fixtures/place-files and
 * returns 404 for ids that have no fixture, like the pipeline does for unknown cities.
 */
export async function mockPlaceFiles(page: Page, onRequest?: (id: string) => void): Promise<void> {
  await page.route(/\/v1\/places\/[^/]+\.json$/, async (route) => {
    const id = route.request().url().match(/places\/([^/]+)\.json$/)![1]!;
    onRequest?.(id);
    const fixture = PLACE_FIXTURES[id];
    if (!fixture) {
      await route.fulfill({ status: 404, contentType: "application/json", headers: { "access-control-allow-origin": "*" }, body: JSON.stringify({ error: "not_found" }) });
      return;
    }
    await route.fulfill({ status: 200, contentType: "application/json", headers: { "access-control-allow-origin": "*" }, body: readFileSync(fixturePath(fixture), "utf8") });
  });
}

/** Records the host of every network request the page makes (data:, blob: and about: are local). */
export function trackRequestHosts(page: Page): { hosts: () => string[]; urls: () => string[] } {
  const urls: string[] = [];
  page.on("request", (request) => {
    const url = request.url();
    if (/^(data|blob|about):/.test(url)) return;
    urls.push(url);
  });
  return { hosts: () => [...new Set(urls.map((u) => new URL(u).host))], urls: () => urls };
}
