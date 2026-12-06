// Desktop place view: offline city search (REQ-PLC-002) plus the live sky of the chosen city.
import AxeBuilder from "@axe-core/playwright";
import { expect, test, type Page } from "@playwright/test";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { mockPlaceFiles } from "./helpers.ts";

const strings = (locale: string): Record<string, string> =>
  JSON.parse(readFileSync(fileURLToPath(new URL(`../../docs/strings/${locale}.json`, import.meta.url)), "utf8"));
const s = strings("en");

const INDEX = /city-index\.v1\.json\.gz$/;
// 15:30 UTC is 16:30 in Krakow (UTC+1). Vancouver times come from the browser's own tz data: newer ICU
// versions know British Columbia moved to permanent daylight time in 2026, Node 24 may not.
const NOW = new Date("2026-11-29T15:30:00Z");

async function open(page: Page, path = "/en/place/") {
  await page.clock.install({ time: NOW });
  await mockPlaceFiles(page);
  const indexRequests: string[] = [];
  page.on("request", (r) => INDEX.test(r.url()) && indexRequests.push(r.url()));
  await page.goto(path);
  return indexRequests;
}

const localTime = (page: Page, tz: string) =>
  page.evaluate((zone) => new Intl.DateTimeFormat("en", { hour: "2-digit", minute: "2-digit", hourCycle: "h23", timeZone: zone }).format(new Date()), tz);

const search = (page: Page) => page.getByRole("searchbox", { name: s["web.place.search_label"]! });

test("result rows are styled: full-width buttons with the name, region and time apart", async ({ page }) => {
  await open(page);
  await search(page).fill("Vanc");
  const first = page.locator("[data-city-id]").first();
  await expect(first).toBeVisible();
  const list = page.locator("[data-results]");
  const [rowWidth, listWidth] = [(await first.boundingBox())!.width, (await list.boundingBox())!.width];
  expect(rowWidth).toBeGreaterThan(listWidth - 2);
  const style = await first.evaluate((el) => {
    const cs = getComputedStyle(el);
    return { display: cs.display, background: cs.backgroundColor };
  });
  expect(style.display).toBe("grid");
  expect(style.background).toBe("rgba(0, 0, 0, 0)");
  const name = (await first.locator("strong").boundingBox())!;
  const region = (await first.locator("span").boundingBox())!;
  const time = (await first.locator("time").boundingBox())!;
  expect(region.y).toBeGreaterThanOrEqual(name.y + name.height - 1);
  expect(time.x).toBeGreaterThanOrEqual(name.x + name.width);
});

test("the 6.7 MB city index is not fetched until the search is used", async ({ page }) => {
  const requests = await open(page);
  await expect(search(page)).toBeVisible();
  await page.waitForLoadState("networkidle");
  expect(requests).toEqual([]);
  await search(page).focus();
  await expect.poll(() => requests.length).toBe(1);
});

test("other pages never fetch the city index", async ({ page }) => {
  for (const path of ["/en/", "/s/1717512/"]) {
    const requests = await open(page, path);
    await page.waitForLoadState("networkidle");
    expect(requests, path).toEqual([]);
  }
});

test('"Vanc" shows both Vancouvers, Canada first, each with its local time', async ({ page }) => {
  await open(page);
  await search(page).fill("Vanc");
  const items = page.locator("[data-city-id]");
  await expect.poll(async () => (await items.evaluateAll((els) => els.map((e) => e.getAttribute("data-city-id")))).slice(0, 2)).toEqual(["6173331", "5814616"]);
  await expect(items.nth(0)).toContainText("Vancouver");
  await expect(items.nth(0)).toContainText("CA");
  await expect(items.nth(0).locator("time")).toHaveText(await localTime(page, "America/Vancouver"));
  await expect(items.nth(1)).toContainText("US");
  await expect(items.nth(1).locator("time")).toHaveText(await localTime(page, "America/Los_Angeles"));
});

test("typing sends no network requests at all, even with the network off", async ({ page, context }) => {
  await open(page);
  await search(page).focus();
  await expect(page.getByTestId("place-status")).toHaveText("", { timeout: 60_000 });
  await search(page).fill("V");
  await expect(page.locator("[data-city-id]").first()).toBeVisible();

  const sent: string[] = [];
  page.on("request", (r) => sent.push(r.url()));
  await context.setOffline(true);
  await search(page).clear();
  await search(page).pressSequentially("Vancouver", { delay: 20 });
  await expect(page.locator("[data-city-id]").first()).toContainText("Vancouver");
  await search(page).fill("krak");
  await expect(page.locator("[data-city-id]").first()).toContainText(/Krak/);
  await context.setOffline(false);
  expect(sent).toEqual([]);
});

test("diacritics fold and an unknown query says so", async ({ page }) => {
  await open(page);
  await search(page).fill("Tromsø");
  await expect(page.locator('[data-city-id="3133895"]')).toBeVisible({ timeout: 60_000 });
  await search(page).fill("zzzzqx");
  await expect(page.getByTestId("place-status")).toHaveText(s["web.place.no_results"]!);
});

test("choosing a result shows its live sky, local time and weather", async ({ page }) => {
  await open(page);
  await search(page).fill("krak");
  await page.locator('[data-city-id="3094802"]').click({ timeout: 60_000 });
  await expect(page.getByTestId("card-city")).toContainText("Kraków");
  await expect(page.getByTestId("card-time")).toContainText("16:30");
  await expect(page.locator("svg[data-sky]")).toHaveCount(1);
  await expect(page.locator("svg[data-sky]")).toHaveAttribute("aria-label", /Kraków, 16:30/);
});

test("a city without a place file says the sky is unavailable", async ({ page }) => {
  await open(page);
  await search(page).fill("Vanc");
  await page.locator('[data-city-id="6173331"]').click({ timeout: 60_000 });
  await expect(page.getByTestId("card-error")).toHaveText(s["web.card.error"]!);
});

test("Dutch route uses Dutch copy", async ({ page }) => {
  await open(page, "/nl/place/");
  const nl = strings("nl");
  await expect(page.getByRole("heading", { level: 1 })).toHaveText(nl["web.place.title"]!);
  await expect(page.getByRole("searchbox", { name: nl["web.place.search_label"]! })).toBeVisible();
});

test("passes axe WCAG 2.2 AA with decidable contrast", async ({ page }) => {
  await open(page);
  await search(page).fill("Vanc");
  await expect(page.locator("[data-city-id]").first()).toBeVisible({ timeout: 60_000 });
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa", "wcag22aa"]).analyze();
  expect(results.violations.map((v) => `${v.id}: ${v.nodes.map((n) => n.target).join(" ")}`)).toEqual([]);
  expect(results.incomplete.filter((i) => i.id === "color-contrast")).toEqual([]);
});
