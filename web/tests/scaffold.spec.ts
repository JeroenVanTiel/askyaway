import { expect, test } from "@playwright/test";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const strings = (locale: string): Record<string, string> =>
  JSON.parse(readFileSync(fileURLToPath(new URL(`../../docs/strings/${locale}.json`, import.meta.url)), "utf8"));

for (const locale of ["en", "nl"] as const) {
  test(`/${locale}/ serves the page in ${locale} with copy from docs/strings`, async ({ page }) => {
    const res = await page.goto(`/${locale}/`);
    expect(res?.status()).toBe(200);
    await expect(page.locator("html")).toHaveAttribute("lang", locale);
    await expect(page.locator("html")).toHaveAttribute("dir", "ltr");
    await expect(page.getByRole("heading", { level: 1 })).toHaveText(strings(locale)["web.landing.title"]!);
  });
}

test("the two locales have different copy", async () => {
  expect(strings("en")["web.landing.title"]).not.toBe(strings("nl")["web.landing.title"]);
});

test("unknown routes return the 404 page", async ({ page }) => {
  const res = await page.goto("/does-not-exist/");
  expect(res?.status()).toBe(404);
});
