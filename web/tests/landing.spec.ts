import AxeBuilder from "@axe-core/playwright";
import { expect, test } from "@playwright/test";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const strings = (locale: string): Record<string, string> =>
  JSON.parse(readFileSync(fileURLToPath(new URL(`../../docs/strings/${locale}.json`, import.meta.url)), "utf8"));

const LOCALES = ["en", "nl"] as const;
const other = { en: "nl", nl: "en" } as const;

for (const locale of LOCALES) {
  test.describe(`landing /${locale}/`, () => {
    test("shows the copy from docs/strings", async ({ page }) => {
      await page.goto(`/${locale}/`);
      const s = strings(locale);
      await expect(page.getByRole("heading", { level: 1 })).toHaveText(s["web.landing.title"]!);
      await expect(page.getByText(s["web.landing.lede"]!, { exact: true })).toBeVisible();
      await expect(page.getByRole("heading", { level: 2, name: s["web.landing.how.title"]! })).toBeVisible();
      for (const n of [1, 2, 3]) await expect(page.getByText(s[`web.landing.how.${n}`]!, { exact: true })).toBeVisible();
      await expect(page.getByRole("heading", { level: 2, name: s["web.landing.privacy.title"]! })).toBeVisible();
      await expect(page.getByText(s["web.landing.privacy.body"]!, { exact: true })).toBeVisible();
    });

    test("has store links and a link to the place view", async ({ page }) => {
      await page.goto(`/${locale}/`);
      const s = strings(locale);
      const appStore = page.getByRole("link", { name: s["web.landing.cta.appstore"]! });
      const play = page.getByRole("link", { name: s["web.landing.cta.playstore"]! });
      await expect(appStore).toHaveAttribute("href", /^https:\/\//);
      await expect(play).toHaveAttribute("href", /^https:\/\//);
      await expect(page.getByRole("link", { name: s["web.landing.try"]! })).toHaveAttribute("href", `/${locale}/place/`);
    });

    test("draws a sky behind the hero, hidden from assistive technology", async ({ page }) => {
      await page.goto(`/${locale}/`);
      const svg = page.locator("svg[data-sky]");
      await expect(svg).toHaveCount(1);
      await expect(svg).toHaveAttribute("aria-hidden", "true");
    });

    test("switches language", async ({ page }) => {
      await page.goto(`/${locale}/`);
      const o = other[locale];
      const link = page.getByRole("link", { name: strings(locale)["web.lang.switch"]! });
      await expect(link).toHaveAttribute("lang", o);
      await expect(link).toHaveAttribute("href", `/${o}/`);
      await link.click();
      await expect(page).toHaveURL(new RegExp(`/${o}/$`));
      await expect(page.locator("html")).toHaveAttribute("lang", o);
    });

    test("passes axe WCAG 2.2 AA including text contrast on the sky", async ({ page }) => {
      await page.goto(`/${locale}/`);
      const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa", "wcag22aa"]).analyze();
      expect(results.violations.map((v) => `${v.id}: ${v.nodes.map((n) => n.target).join(" ")}`)).toEqual([]);
      // Contrast must be decidable, not skipped because the background could not be computed.
      expect(results.incomplete.filter((i) => i.id === "color-contrast").map((i) => i.nodes.map((n) => n.target))).toEqual([]);
    });

    test("reflows at 320 px without horizontal scrolling", async ({ page }) => {
      await page.setViewportSize({ width: 320, height: 640 });
      await page.goto(`/${locale}/`);
      const overflow = await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
      expect(overflow).toBeLessThanOrEqual(0);
    });
  });
}

test("/ is the English landing page and points to /en/ as canonical", async ({ page }) => {
  await page.goto("/");
  await expect(page.locator("html")).toHaveAttribute("lang", "en");
  await expect(page.getByRole("heading", { level: 1 })).toHaveText(strings("en")["web.landing.title"]!);
  await expect(page.locator('link[rel="canonical"]')).toHaveAttribute("href", /\/en\/$/);
});

test("both locales are linked as alternates", async ({ page }) => {
  await page.goto("/en/");
  await expect(page.locator('link[rel="alternate"][hreflang="nl"]')).toHaveAttribute("href", /\/nl\/$/);
  await expect(page.locator('link[rel="alternate"][hreflang="en"]')).toHaveAttribute("href", /\/en\/$/);
});
