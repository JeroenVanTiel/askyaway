// Renders docs/design/sky-v2/sheet.html to PNG for owner review (design draft, not part of CI).
const path = require("node:path");
const { chromium } = require("playwright");

(async () => {
  const root = path.resolve(__dirname, "..");
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1420, height: 900 }, deviceScaleFactor: 1.5 });
  const errors = [];
  page.on("pageerror", (e) => errors.push(e.message));
  await page.goto("file:///" + path.join(root, "docs/design/sky-v2/sheet.html").replace(/\\/g, "/"));
  // Freeze the SVG animations at a moment where rain is mid-fall and a thunder flash is visible.
  await page.evaluate(() => document.querySelectorAll("svg").forEach((s) => { s.pauseAnimations(); s.setCurrentTime(2.6); }));
  await page.screenshot({ path: path.join(root, "docs/design/sky-v2/sheet.png"), fullPage: true });
  const tables = await page.$$("table");
  await tables[0].screenshot({ path: path.join(root, "docs/design/sky-v2/weather.png") });
  await tables[1].screenshot({ path: path.join(root, "docs/design/sky-v2/landscapes.png") });
  await browser.close();
  if (errors.length) { console.error(errors.join("\n")); process.exit(1); }
  console.log("rendered");
})();
