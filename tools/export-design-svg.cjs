// Exports the app icon and a few sky v3 frames as flat SVG files for editing in Inkscape (design draft,
// not part of CI). The sky frames are frozen: no animation, one copy of each cloud, the thunder bolt shown.
// Edits to these files do not flow back into sky.js; they are a sketchpad.
// Usage: node tools/export-design-svg.cjs
const fs = require("node:fs");
const path = require("node:path");
const { chromium } = require("playwright");

const root = path.resolve(__dirname, "..");
const SCALE = 4; // sky frames are 280 × 140 units; open them at 1120 × 560 px
const FRAMES = [
  { file: "clear-day-hills", light: "day", weather: "clear", land: "hills" },
  { file: "partly-golden-hills", light: "golden", weather: "partly", land: "hills" },
  { file: "rain-day-city", light: "day", weather: "rain", land: "city" },
  { file: "snow-day-mountains", light: "day", weather: "snow", land: "mountains" },
  { file: "thunder-dawn-coast", light: "twilight", weather: "thunder", land: "coast" },
  { file: "clear-night-hills", light: "night", weather: "clear", land: "hills" },
];

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage();
  const errors = [];
  page.on("pageerror", (e) => errors.push(e.message));
  const scripts = ["docs/design/sky-v3/sky.js", "docs/design/icon/icons.js"]
    .map((p) => `<script>${fs.readFileSync(path.join(root, p), "utf8")}</script>`).join("");
  await page.setContent(`<!doctype html><body>${scripts}</body>`);

  const files = await page.evaluate(({ frames, scale }) => {
    const INK = "http://www.inkscape.org/namespaces/inkscape";
    const finish = (doc) => {
      doc.documentElement.setAttribute("xmlns:inkscape", INK);
      return '<?xml version="1.0" encoding="UTF-8"?>\n' + new XMLSerializer().serializeToString(doc);
    };
    const label = (el, name) => el && el.setAttributeNS(INK, "inkscape:label", name);
    const out = {};
    frames.forEach((fr, i) => {
      const w = weatherList().find((x) => x.id === fr.weather);
      const doc = new DOMParser().parseFromString(sky(fr.light, w, 100 + i, fr.land), "image/svg+xml");
      const svg = doc.documentElement;
      svg.setAttribute("width", 280 * scale);
      svg.setAttribute("height", 140 * scale);
      // Gliding clouds: keep the laid-out copy, drop the one waiting off-canvas (one loop to the right).
      let n = 0;
      doc.querySelectorAll("animateTransform[data-glide]").forEach((a) => {
        const g = a.parentElement;
        a.previousElementSibling?.remove(); // the second copy is written right before the glide
        if (!g.querySelector("path[d^='M 6 0']")) label(g.parentElement, `cloud ${++n}`);
      });
      // Thunder: show the bolt, drop the full-sky flash.
      doc.querySelectorAll("animate").forEach((a) => {
        const el = a.parentElement;
        if (el.getAttribute("opacity") !== "0") return;
        if (el.tagName === "rect") el.remove();
        else { el.setAttribute("opacity", "1"); label(el, "lightning"); }
      });
      // Rain, snow and hail start above the card and are moved in by their animation: freeze each one where it
      // is at the still moment the sheet shows (2.6 s).
      const at = (a, t) => {
        const vals = a.getAttribute("values").split(";").map((v) => v.trim().split(/[ ,]+/).map(Number));
        const keys = a.getAttribute("keyTimes")?.split(";").map(Number) ?? vals.map((_, k) => k / (vals.length - 1));
        const dur = parseFloat(a.getAttribute("dur")), begin = parseFloat(a.getAttribute("begin") || "0");
        const u = ((((t - begin) % dur) + dur) % dur) / dur;
        let k = keys.findIndex((x, j) => j > 0 && u <= x); if (k < 1) k = keys.length - 1;
        const s = (u - keys[k - 1]) / (keys[k] - keys[k - 1] || 1);
        return vals[k].map((v, j) => +(vals[k - 1][j] + (v - vals[k - 1][j]) * s).toFixed(1));
      };
      doc.querySelectorAll("line > animateTransform, circle > animateTransform").forEach((a) => {
        a.parentElement.setAttribute("transform", `translate(${at(a, 2.6).join(" ")})`);
      });
      doc.querySelectorAll("circle > animate[attributeName='cy']").forEach((a) => a.parentElement.setAttribute("cy", at(a, 2.6)[0]));
      doc.querySelectorAll("animate, animateTransform").forEach((a) => a.remove());
      label(doc.querySelector("rect[fill^='url(#g']"), "sky");
      label(doc.querySelector("g[mask]"), "rain or snow");
      const texts = doc.querySelectorAll("text");
      label(texts[0], "time (placeholder)");
      label(texts[1], "temperature (placeholder)");
      out[`docs/design/sky-v3/svg/${fr.file}.svg`] = finish(doc);
    });
    const icon = new DOMParser().parseFromString(ICONS.apart.svg(), "image/svg+xml");
    out["docs/design/icon/app-icon.svg"] = finish(icon);
    return out;
  }, { frames: FRAMES, scale: SCALE });

  await browser.close();
  if (errors.length) { console.error(errors.join("\n")); process.exit(1); }
  fs.mkdirSync(path.join(root, "docs/design/sky-v3/svg"), { recursive: true });
  for (const [rel, text] of Object.entries(files)) {
    fs.writeFileSync(path.join(root, rel), text);
    console.log("wrote", rel);
  }
})();
