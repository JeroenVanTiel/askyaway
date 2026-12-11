// Exports an icon variant from docs/design/icon/icons.js as the 1024×1024 iOS app icon: an RGB PNG
// with no alpha channel, which App Store Connect requires.
// Usage: node tools/export-app-icon.cjs [variant] [out]   (defaults: apart, the app's AppIcon)
const { chromium } = require("playwright");
const fs = require("fs");
const path = require("path");
const zlib = require("zlib");

const root = path.resolve(__dirname, "..");
const variant = process.argv[2] || "apart";
const out = process.argv[3] || path.join(root, "ios/SkyAway/Assets.xcassets/AppIcon.appiconset/AppIcon.png");
// icons.js is a plain browser script (the repo is ESM), so evaluate it rather than require it.
const ICONS = new Function(fs.readFileSync(path.join(root, "docs/design/icon/icons.js"), "utf8") + "\nreturn ICONS;")();
if (!ICONS[variant]) throw new Error(`unknown variant ${variant}: ${Object.keys(ICONS).join(", ")}`);

function crc32(buf) {
  let c, crc = 0xffffffff;
  for (const b of buf) { c = (crc ^ b) & 0xff; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; crc = (crc >>> 8) ^ c; }
  return (crc ^ 0xffffffff) >>> 0;
}
function chunk(type, data) {
  const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
  const td = Buffer.concat([Buffer.from(type), data]);
  const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(td));
  return Buffer.concat([len, td, crc]);
}
function rgbPng(rgba, w, h) {
  const raw = Buffer.alloc((w * 3 + 1) * h);
  for (let y = 0; y < h; y++) {
    raw[y * (w * 3 + 1)] = 0; // filter: none
    for (let x = 0; x < w; x++) for (let c = 0; c < 3; c++) raw[y * (w * 3 + 1) + 1 + x * 3 + c] = rgba[(y * w + x) * 4 + c];
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 2; // 8-bit RGB
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", ihdr),
    chunk("IDAT", zlib.deflateSync(raw, { level: 9 })), chunk("IEND", Buffer.alloc(0))]);
}

(async () => {
  const b = await chromium.launch();
  const p = await b.newPage();
  const rgba = await p.evaluate(async (svg) => {
    const img = new Image();
    img.src = "data:image/svg+xml;base64," + btoa(svg);
    await img.decode();
    const c = document.createElement("canvas"); c.width = c.height = 1024;
    const g = c.getContext("2d"); g.drawImage(img, 0, 0, 1024, 1024);
    return Array.from(g.getImageData(0, 0, 1024, 1024).data);
  }, ICONS[variant].svg());
  await b.close();
  fs.mkdirSync(path.dirname(out), { recursive: true });
  fs.writeFileSync(out, rgbPng(rgba, 1024, 1024));
  console.log("wrote", out);
})();
