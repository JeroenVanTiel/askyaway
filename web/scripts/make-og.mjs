// Renders the static fallback OG image (public/og-default.png, 1200x630) from a golden-hour gradient.
// Run once when the artwork changes: node scripts/make-og.mjs  (needs @resvg/resvg-js from tools).
import { writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { Resvg } from "@resvg/resvg-js";

const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="630" viewBox="0 0 1200 630">
<defs>
<linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#4E7DB8"/><stop offset="0.55" stop-color="#C29890"/><stop offset="1" stop-color="#F3CEA5"/></linearGradient>
<radialGradient id="s"><stop offset="0" stop-color="#FFF1B8" stop-opacity="0.7"/><stop offset="1" stop-color="#FFF1B8" stop-opacity="0"/></radialGradient>
</defs>
<rect width="1200" height="630" fill="url(#g)"/>
<circle cx="880" cy="440" r="240" fill="url(#s)"/>
<circle cx="880" cy="440" r="56" fill="#FFF6D6"/>
<path d="M0 540C250 500 450 520 700 512S1000 500 1200 512V630H0Z" fill="#414E68"/>
</svg>`;

const out = join(dirname(fileURLToPath(import.meta.url)), "..", "public", "og-default.png");
writeFileSync(out, new Resvg(svg).render().asPng());
console.log(`wrote ${out}`);
