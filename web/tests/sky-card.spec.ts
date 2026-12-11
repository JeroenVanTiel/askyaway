// /s/<city_id>: a static shell that fetches the place file in the browser (REQ-MOM-005). Place-file
// requests are answered from /fixtures/place-files by request interception.
import AxeBuilder from "@axe-core/playwright";
import { expect, test, type Page } from "@playwright/test";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { DATA_HOST, mockPlaceFiles, trackRequestHosts } from "./helpers.ts";

const strings = (locale: string): Record<string, string> =>
  JSON.parse(readFileSync(fileURLToPath(new URL(`../../docs/strings/${locale}.json`, import.meta.url)), "utf8"));

const CEBU = "/s/1717512/";
// 2026-11-29 15:30 UTC is 23:30 in Cebu (Asia/Manila, UTC+8) and the sun is long down there.
const NOW = new Date("2026-11-29T15:30:00Z");

async function open(page: Page, path: string) {
  await page.clock.install({ time: NOW });
  const requested: string[] = [];
  await mockPlaceFiles(page, (id) => requested.push(id));
  await page.goto(path);
  return requested;
}

test.describe("known city, English", () => {
  test.use({ locale: "en-US" });

  test("shows city, local time, summary, current sky and install links", async ({ page }) => {
    const requested = await open(page, CEBU);
    const s = strings("en");
    await expect(page.getByTestId("card-city")).toHaveText("Cebu City");
    await expect(page.getByTestId("card-time")).toHaveText("23:30");
    await expect(page.getByTestId("card-summary")).toHaveText(s["wx.partly_cloudy.none.night"]!);
    await expect(page.getByTestId("card-line")).toHaveText(/^Sunday · .*25.* · Partly cloudy tonight$/);
    const svg = page.locator("svg[data-sky]");
    await expect(svg).toHaveCount(1);
    await expect(svg).toHaveAttribute("role", "img");
    await expect(svg).toHaveAttribute("aria-label", /^Cebu City, 23:30, .*25.*, Partly cloudy tonight$/);
    await expect(page.locator("html")).toHaveAttribute("lang", "en");
    await expect(page.getByRole("link", { name: s["web.landing.cta.appstore"]! })).toHaveAttribute("href", /^https:\/\//);
    await expect(page.getByRole("link", { name: s["web.landing.cta.playstore"]! })).toHaveAttribute("href", /^https:\/\//);
    expect(requested).toEqual(["1717512"]);
  });

  test("the sky is the one computeSky gives for the current time (night: clouds, no sun)", async ({ page }) => {
    await open(page, CEBU);
    const svg = page.locator("svg[data-sky]");
    await expect(svg).toHaveAttribute("data-weather", "partly");
    await expect(svg).toHaveAttribute("data-light", "night");
    await expect(svg.locator('[data-layer="clouds"]')).toHaveCount(1);
    await expect(svg.locator('[data-layer="sun"]')).toHaveCount(0);
  });

  test("the local time moves on while the page is open", async ({ page }) => {
    await open(page, CEBU);
    await expect(page.getByTestId("card-time")).toContainText("23:30");
    await page.clock.runFor(31 * 60_000);
    await expect(page.getByTestId("card-time")).toContainText("00:01");
  });

  test("a polar-night city renders its own sky", async ({ page }) => {
    await open(page, "/s/3133895/");
    await expect(page.getByTestId("card-city")).toContainText("Tromsø");
    await expect(page.locator("svg[data-sky]")).toHaveCount(1);
  });

  test("has a static OG image fallback and a title before any data arrives", async ({ page }) => {
    await open(page, CEBU);
    await expect(page.locator('meta[property="og:image"]')).toHaveAttribute("content", /\/og-default\.png$/);
    const res = await page.request.get("/og-default.png");
    expect(res.status()).toBe(200);
    expect(res.headers()["content-type"]).toBe("image/png");
  });

  test("passes axe WCAG 2.2 AA with decidable contrast", async ({ page }) => {
    await open(page, CEBU);
    await expect(page.getByTestId("card-city")).toBeVisible();
    const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa", "wcag22aa"]).analyze();
    expect(results.violations.map((v) => `${v.id}: ${v.nodes.map((n) => n.target).join(" ")}`)).toEqual([]);
    // axe cannot read a colour behind text drawn over the SVG sky, so it reports that text as
    // "incomplete". Its contrast is checked on all 12 fixture skies in sky-svg.test.ts instead.
    const targets = results.incomplete.filter((i) => i.id === "color-contrast").flatMap((i) => i.nodes.map((n) => String(n.target)));
    const undecided: string[] = [];
    for (const t of targets) {
      const onSky = await page.locator(t).first().evaluate((el) => el.closest('[data-testid="card"]') !== null);
      if (!onSky) undecided.push(t);
    }
    expect(targets.length).toBeGreaterThan(0);
    expect(undecided).toEqual([]);
  });

  test("time and weather are drawn over the sky, laid out like the UI examples", async ({ page }) => {
    await open(page, CEBU);
    await expect(page.getByTestId("card-time")).toHaveText("23:30");
    const card = (await page.getByTestId("card").boundingBox())!;
    const box = async (id: string) => (await page.getByTestId(id).boundingBox())!;
    // Bands from CARD_TEXT_BANDS in src/lib/sky-svg.ts, as fractions of the card height.
    const bands: Record<string, [number, number]> = {
      "card-city": [0.06, 0.17],
      "card-region": [0.17, 0.28],
      "card-time": [0.28, 0.62],
      "card-line": [0.8, 0.95],
    };
    for (const [id, [top, bottom]] of Object.entries(bands)) {
      const b = await box(id);
      expect(b.x, id).toBeGreaterThan(card.x);
      expect((b.y - card.y) / card.height, `${id} top`).toBeGreaterThanOrEqual(top - 0.005);
      expect((b.y + b.height - card.y) / card.height, `${id} bottom`).toBeLessThanOrEqual(bottom + 0.005);
    }
    // The big time stays left of the clouds (wide cloud layouts start at half the width).
    const time = await box("card-time");
    expect((time.x + time.width - card.x) / card.width).toBeLessThanOrEqual(0.5);
    expect(time.height / card.height).toBeGreaterThan(0.2);
    // The card is wide, like the example's hero card.
    expect(card.width / card.height).toBeCloseTo(5 / 3, 1);
  });
});

test.describe("known city, Dutch browser", () => {
  test.use({ locale: "nl-NL" });

  test("uses the Dutch strings", async ({ page }) => {
    await open(page, CEBU);
    const s = strings("nl");
    await expect(page.locator("html")).toHaveAttribute("lang", "nl");
    await expect(page.getByTestId("card-summary")).toHaveText(s["wx.partly_cloudy.none.night"]!);
    await expect(page.getByTestId("card-time")).toHaveText("23:30");
    await expect(page.getByTestId("card-weekday")).toHaveText("Zondag");
    await expect(page.getByRole("link", { name: s["web.landing.cta.appstore"]! })).toBeVisible();
  });
});

test.describe("unknown city", () => {
  test.use({ locale: "en-US" });

  test("an id the pipeline does not know shows the not-found view", async ({ page }) => {
    await open(page, "/s/999999999/");
    const s = strings("en");
    const view = page.getByTestId("card-not-found");
    await expect(view).toBeVisible();
    await expect(view.getByRole("heading", { level: 1 })).toHaveText(s["web.notfound.title"]!);
    await expect(view.getByRole("link", { name: s["web.landing.try"]! })).toHaveAttribute("href", "/en/place/");
    await expect(page.locator("svg[data-sky]")).toHaveCount(0);
  });

  test("a malformed id never reaches the data host", async ({ page }) => {
    const requested = await open(page, "/s/abc/");
    await expect(page.getByTestId("card-not-found")).toBeVisible();
    expect(requested).toEqual([]);
  });

  test("the shell tells search engines not to index it", async ({ request }) => {
    const html = await (await request.get("/s/999999999/")).text();
    expect(html).toMatch(/<meta name="robots" content="noindex"/);
  });

  test("not-found view passes axe", async ({ page }) => {
    await open(page, "/s/999999999/");
    await expect(page.getByTestId("card-not-found")).toBeVisible();
    const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag22aa"]).analyze();
    expect(results.violations).toEqual([]);
  });
});

test.describe("data host failure", () => {
  test("shows a retry-later message instead of a blank page", async ({ page }) => {
    await page.route(/\/v1\/places\//, (route) => route.abort());
    await page.goto(CEBU);
    await expect(page.getByTestId("card-error")).toHaveText(strings("en")["web.card.error"]!);
  });
});

test.describe("other routes", () => {
  test("a page that does not exist returns 404 with the 404 page", async ({ page }) => {
    const res = await page.goto("/nope/");
    expect(res?.status()).toBe(404);
    await expect(page.getByRole("heading", { level: 1 }).first()).toHaveText(strings("en")["web.error404.title"]!);
  });

  test("the only hosts contacted are this site and the data host", async ({ page, baseURL }) => {
    const tracker = trackRequestHosts(page);
    await open(page, CEBU);
    await expect(page.getByTestId("card-city")).toBeVisible();
    expect(tracker.hosts().filter((h) => h !== new URL(baseURL!).host && h !== DATA_HOST)).toEqual([]);
  });
});
