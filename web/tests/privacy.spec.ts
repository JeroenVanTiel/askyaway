// Privacy promise (spec section 9, informs OQ-06): no cookies, no trackers. Every page may talk to
// its own origin and to the configured data host, nothing else.
import { expect, test } from "@playwright/test";
import { DATA_HOST, mockPlaceFiles, trackRequestHosts } from "./helpers.ts";

// Pages checked. Later sprint tasks add their routes here (sky card, place view).
const PAGES = ["/", "/en/", "/nl/", "/privacy/", "/contact/", "/en/privacy/", "/nl/privacy/", "/en/contact/", "/nl/contact/", "/s/1717512/", "/s/999999999/", "/nope/", "/en/place/", "/nl/place/"];

test.describe("no cookies and no third-party requests", () => {
  for (const path of PAGES) {
    test(`${path}`, async ({ page, baseURL }) => {
      await mockPlaceFiles(page);
      const tracker = trackRequestHosts(page);
      await page.goto(path, { waitUntil: "networkidle" });

      const own = new URL(baseURL!).host;
      const foreign = tracker.hosts().filter((h) => h !== own && h !== DATA_HOST);
      expect(foreign, `unexpected hosts: ${foreign.join(", ")}`).toEqual([]);

      expect(await page.context().cookies()).toEqual([]);
      expect(await page.evaluate(() => document.cookie)).toBe("");
      expect(await page.evaluate(() => localStorage.length + sessionStorage.length)).toBe(0);
    });
  }
});

test("the host check catches a third-party request", async ({ page, baseURL }) => {
  // Guard against a vacuous test: a page that calls a tracker must be reported.
  await page.route("https://tracker.example.invalid/**", (route) => route.fulfill({ status: 204 }));
  const tracker = trackRequestHosts(page);
  await page.goto("/en/");
  await page.evaluate(() => fetch("https://tracker.example.invalid/pixel", { mode: "no-cors" }));
  const foreign = tracker.hosts().filter((h) => h !== new URL(baseURL!).host && h !== DATA_HOST);
  expect(foreign).toEqual(["tracker.example.invalid"]);
});

test("the server sets no cookie headers", async ({ request }) => {
  for (const path of PAGES) {
    const res = await request.get(path);
    expect(res.headers()["set-cookie"], path).toBeUndefined();
  }
});
