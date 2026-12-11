// A Sky Away app icon variants (design only). Each returns a full-bleed 1024×1024 SVG: no rounded
// corners and no transparency, because iOS applies its own mask. Clouds use the app's stacked pills
// (base pill ratio 0.27, top pill 0.62 wide, 0.6 of it above the base, both 95 % opaque).

const S = 1024;

function grad(id, stops, x2 = 0, y2 = 1) {
  return `<linearGradient id="${id}" x1="0" y1="0" x2="${x2}" y2="${y2}">${stops
    .map(([o, c]) => `<stop offset="${o}" stop-color="${c}"/>`).join("")}</linearGradient>`;
}

// The app's stacked cloud: x, y = top-left of the base pill.
function cloud(x, y, w, fill, { topOffset = 0.14, opacity = 0.95 } = {}) {
  const h = w * 0.27, tw = w * 0.62, th = tw * 0.27, tx = x + w * topOffset, ty = y - th * 0.6;
  return `<rect x="${tx}" y="${ty}" width="${tw}" height="${th}" rx="${th / 2}" fill="${fill}" fill-opacity="${opacity}"/>` +
    `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${h / 2}" fill="${fill}" fill-opacity="${opacity}"/>`;
}

// A person as a pill body with a round head. x = centre, ground = where the body stands, s = body height.
// lean tilts the head towards one side (-1 left, 1 right).
function person(x, ground, s, fill, lean = 0) {
  const bw = s * 0.78, r = s * 0.3;
  return `<rect x="${x - bw / 2}" y="${ground - s}" width="${bw}" height="${s + 40}" rx="${bw / 2}" fill="${fill}"/>` +
    `<circle cx="${x + lean * s * 0.12}" cy="${ground - s - r * 0.82}" r="${r}" fill="${fill}"/>`;
}

function stars(list, fill = "#FFFFFF") {
  return list.map(([x, y, r, o = 0.85]) => `<circle cx="${x}" cy="${y}" r="${r}" fill="${fill}" opacity="${o}"/>`).join("");
}

function svg(defs, body) {
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${S} ${S}" width="${S}" height="${S}"><defs>${defs}</defs>${body}</svg>`;
}

// Soft warm light around a low sun.
const GLOW = `<radialGradient id="glow" cx="0.5" cy="0.5" r="0.5"><stop offset="0" stop-color="#FFD9A0" stop-opacity="0.55"/><stop offset="1" stop-color="#FFD9A0" stop-opacity="0"/></radialGradient>`;

const DUSK = [[0, "#141C3E"], [0.42, "#3A3C78"], [0.66, "#9C6A92"], [0.8, "#E79A84"], [0.9, "#F6CFA0"]];

const ICONS = {
  // A. The owner's concept, redrawn: two people together, big enough to read on the home screen.
  together: {
    label: "A · Together",
    note: "Your idea, redrawn: two people sharing one dusk sky. Bigger figures, one pill cloud, three stars.",
    svg: () => svg(grad("sky", DUSK) + GLOW,
      `<rect width="${S}" height="${S}" fill="url(#sky)"/>` +
      stars([[180, 170, 7], [360, 110, 5], [600, 200, 6, 0.7]]) +
      `<circle cx="720" cy="740" r="260" fill="url(#glow)"/><circle cx="720" cy="748" r="132" fill="#FFD98E"/>` +
      cloud(610, 300, 330, "#C7B4DE") +
      `<path d="M0 772 C 260 730 520 742 1024 760 L1024 1024 L0 1024 Z" fill="#6B5A93"/>` +
      `<path d="M0 860 C 300 780 640 790 1024 850 L1024 1024 L0 1024 Z" fill="#232447"/>` +
      person(420, 812, 178, "#232447", 0) + person(538, 816, 150, "#232447", -1.6)),
  },
  // B. Apart: one person on each hill, the same sun rising between them.
  apart: {
    label: "B · Apart, one sky",
    note: "Two people on two hills, the same sun between them: far apart, under one sky.",
    svg: () => svg(grad("sky", DUSK) + GLOW,
      `<rect width="${S}" height="${S}" fill="url(#sky)"/>` +
      stars([[150, 150, 6], [870, 130, 7], [520, 90, 5, 0.7]]) +
      `<circle cx="512" cy="792" r="260" fill="url(#glow)"/><circle cx="512" cy="800" r="120" fill="#FFD98E"/>` +
      cloud(330, 330, 360, "#C7B4DE") +
      // a far, flat horizon between the hills, so the sun sits on it as a half circle
      `<rect x="0" y="800" width="${S}" height="${S - 800}" fill="#6B5A93"/>` +
      `<path d="M0 700 C 120 650 260 660 360 740 C 410 780 440 830 470 1024 L0 1024 Z" fill="#232447"/>` +
      `<path d="M1024 690 C 900 640 760 650 664 732 C 614 776 584 830 554 1024 L1024 1024 Z" fill="#2B2A52"/>` +
      person(215, 672, 132, "#232447", 1) + person(812, 664, 132, "#2B2A52", -1)),
  },
  // C. Two skies: day on one side, night on the other, one cloud joining them. Time zones, made visible.
  twoSkies: {
    label: "C · Two skies",
    note: "Your day, their night. One cloud links both skies; one person in each.",
    svg: () => svg(
      grad("day", [[0, "#3F72B4"], [1, "#9CC2E6"]]) + grad("night", [[0, "#0A0F24"], [1, "#2B3458"]]) +
      `<linearGradient id="blend" x1="0" y1="0" x2="1" y2="0"><stop offset="0.3" stop-color="#fff"/><stop offset="0.7" stop-color="#000"/></linearGradient>` +
      `<mask id="dayside"><rect width="${S}" height="${S}" fill="url(#blend)"/></mask>` +
      grad("ground", [[0.4, "#3C5A7C"], [0.6, "#151A30"]], 1, 0),
      `<rect width="${S}" height="${S}" fill="url(#night)"/><rect width="${S}" height="${S}" fill="url(#day)" mask="url(#dayside)"/>` +
      stars([[700, 150, 6], [880, 240, 7], [790, 380, 5, 0.7], [930, 120, 4, 0.6]]) +
      `<circle cx="230" cy="260" r="96" fill="#FFE68F"/>` +
      `<circle cx="800" cy="250" r="78" fill="#E9ECF5"/><circle cx="836" cy="228" r="70" fill="#1A2244"/>` +
      cloud(330, 470, 380, "#E6ECF6") +
      `<path d="M0 800 C 300 740 700 740 1024 800 L1024 1024 L0 1024 Z" fill="url(#ground)"/>` +
      person(300, 790, 150, "#22304A", 1) + person(724, 790, 150, "#0B0E1C", -1)),
  },
  // D. Just the sky: no figures. The most legible at 29 px.
  sky: {
    label: "D · Just the sky",
    note: "No people: the app's own cloud tucked in front of a low sun. Reads at every size.",
    svg: () => svg(grad("sky", DUSK),
      `<rect width="${S}" height="${S}" fill="url(#sky)"/>` +
      stars([[170, 180, 7], [330, 120, 5, 0.7], [860, 170, 6]]) +
      `<circle cx="600" cy="560" r="190" fill="#FFD98E"/>` +
      cloud(170, 600, 560, "#F3E6F0", { topOffset: 0.3 }) +
      `<path d="M0 860 C 300 800 700 810 1024 870 L1024 1024 L0 1024 Z" fill="#232447"/>`),
  },
};

if (typeof module !== "undefined") module.exports = { ICONS };
