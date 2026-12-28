// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The picture of the home page: a house by the bay at the end of the day. Drawn for VCL, from numbers only.
(function (root) {
  'use strict';
  let seed = 7;
  const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  const n = (v) => Math.round(v * 10) / 10;

  function palm(x, y, h, lean, s, fill) {
    const tx = x + lean, ty = y - h;
    let o = `<g class="palm" style="transform-origin:${n(x)}px ${n(y)}px"><path d="M${n(x - 4 * s)},${y} Q${n(x + lean * 0.15 - 2 * s)},${n(y - h * 0.55)} ${n(tx - 1.6 * s)},${n(ty)} L${n(tx + 1.8 * s)},${n(ty)} Q${n(x + lean * 0.25 + 4 * s)},${n(y - h * 0.5)} ${n(x + 5 * s)},${y} Z" fill="${fill}"/><g fill="${fill}">`;
    for (const [dx, up, drop] of [[-62, 34, 26], [-54, 46, -4], [-36, 52, -26], [-8, 50, -44], [22, 52, -38], [46, 48, -14], [62, 38, 14], [56, 22, 38], [-50, 18, 44], [30, 14, 48], [-22, 12, 50]]) {
      const ex = tx + dx * s, ey = ty + drop * s, cx = tx + dx * 0.45 * s, cy = ty - up * s;
      o += `<path d="M${n(tx)},${n(ty)} Q${n(cx)},${n(cy)} ${n(ex)},${n(ey)} Q${n(cx + 4 * s)},${n(cy + 17 * s)} ${n(tx)},${n(ty + 3 * s)} Z"/>`;
    }
    return o + '</g></g>';
  }
  function city(from, to, base, low, high, fill, lights) {
    let o = '', x = from;
    while (x < to) {
      const w = 16 + rnd() * 30, h = low + rnd() * (high - low) * (0.35 + 0.65 * Math.sin(((x - from) / (to - from)) * Math.PI));
      o += `<rect x="${n(x)}" y="${n(base - h)}" width="${n(w)}" height="${n(h + 1)}" fill="${fill}"/>`;
      if (rnd() > 0.72) o += `<rect x="${n(x + w / 2 - 0.8)}" y="${n(base - h - 12)}" width="1.6" height="12" fill="${fill}"/>`;
      if (lights) for (let r = 5; r < h - 4; r += 7) for (let c = 4; c < w - 4; c += 6) if (rnd() > 0.68) o += `<rect x="${n(x + c)}" y="${n(base - h + r)}" width="2.2" height="2.8" fill="#ffd9a0" opacity="${n(0.35 + rnd() * 0.6)}"/>`;
      x += w + rnd() * 5;
    }
    return o;
  }

  function draw() {
    seed = 7;
    const H = 292;                                                   // the horizon
    let stars = '', shine = '';
    for (let i = 0; i < 46; i++) stars += `<circle cx="${n(rnd() * 1200)}" cy="${n(rnd() * 120)}" r="${n(0.4 + rnd() * 0.8)}" opacity="${n(0.2 + rnd() * 0.6)}"/>`;
    for (let i = 0; i < 13; i++) { const w = 120 - i * 5 + rnd() * 46; shine += `<rect x="${n(690 - w / 2 + (rnd() - 0.5) * 26)}" y="${n(H + 6 + i * 8.6)}" width="${n(w)}" height="${n(1.6 + i * 0.22)}" rx="1.6" opacity="${n(0.75 - i * 0.045)}" style="animation-delay:-${n(i * 0.7)}s"/>`; }
    const glass = (x, y, w, h, k) => {
      let o = `<rect x="${x}" y="${y}" width="${w}" height="${h}" fill="url(#lit)"/>`;
      for (let i = 1; i < k; i++) o += `<rect x="${n(x + (w * i) / k - 0.9)}" y="${y}" width="1.8" height="${h}" fill="#3b2059"/>`;
      return o;
    };
    return `<svg viewBox="0 0 1200 420" preserveAspectRatio="xMaxYMax slice" aria-hidden="true">
<defs>
<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#160a30"/><stop offset=".34" stop-color="#43195f"/><stop offset=".62" stop-color="#a63284"/><stop offset=".84" stop-color="#ff6f7d"/><stop offset="1" stop-color="#ffb173"/></linearGradient>
<linearGradient id="sun" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff0c4"/><stop offset=".6" stop-color="#ffb36b"/><stop offset="1" stop-color="#ff6a86"/></linearGradient>
<radialGradient id="halo"><stop offset="0" stop-color="#ffc98a" stop-opacity=".6"/><stop offset="1" stop-color="#ff7a8a" stop-opacity="0"/></radialGradient>
<linearGradient id="sea" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#c2508c"/><stop offset=".2" stop-color="#6d2f85"/><stop offset=".62" stop-color="#2c1555"/><stop offset="1" stop-color="#150a2c"/></linearGradient>
<linearGradient id="lit" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffe9bd"/><stop offset="1" stop-color="#ffab62"/></linearGradient>
<linearGradient id="slab" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#fff0ea"/><stop offset="1" stop-color="#c9a6dc"/></linearGradient>
<linearGradient id="wall" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#b98bc9"/><stop offset="1" stop-color="#6c4190"/></linearGradient>
<linearGradient id="pool" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#7ff5ea"/><stop offset="1" stop-color="#2bb9c2"/></linearGradient>
<clipPath id="above"><rect width="1200" height="${H}"/></clipPath>
</defs>
<rect width="1200" height="${H + 1}" fill="url(#sky)"/>
<g fill="#fff6ec">${stars}</g>
<g clip-path="url(#above)"><circle cx="690" cy="${H - 26}" r="190" fill="url(#halo)"/><circle cx="690" cy="${H - 26}" r="66" fill="url(#sun)"/></g>
<g class="clouds" fill="#ff9fa8"><rect x="470" y="196" width="190" height="5" rx="2.5" opacity=".34"/><rect x="560" y="206" width="250" height="4" rx="2" opacity=".28"/><rect x="760" y="172" width="150" height="4" rx="2" opacity=".24"/><rect x="250" y="164" width="170" height="4" rx="2" opacity=".16"/><rect x="610" y="236" width="190" height="4" rx="2" opacity=".4"/></g>
<g opacity=".55">${city(150, 640, H, 14, 92, '#7a2f7c', false)}</g>
<g>${city(60, 560, H, 10, 74, '#4a1e66', true)}</g>
<rect y="${H}" width="1200" height="${420 - H}" fill="url(#sea)"/>
<g class="shine" fill="#ffd3a0">${shine}</g>
<path d="M812,420 L812,342 Q836,326 880,324 L1200,318 L1200,420 Z" fill="#2a1546"/>
<path d="M812,342 Q836,326 880,324 L1200,318 L1200,324 L884,330 Q842,332 812,349 Z" fill="#55307a"/>
${palm(1172, 322, 176, 16, 0.98, '#3a1a5c')}
<g><rect x="926" y="232" width="246" height="9" fill="url(#slab)"/><rect x="944" y="241" width="214" height="42" fill="url(#wall)"/>${glass(952, 244, 122, 39, 5)}<rect x="1082" y="248" width="66" height="35" fill="#4c2a70"/>${glass(1096, 254, 38, 22, 2)}
<rect x="888" y="283" width="312" height="9" fill="url(#slab)"/><rect x="908" y="292" width="292" height="32" fill="url(#wall)"/>${glass(918, 294, 176, 30, 7)}${glass(1112, 298, 74, 26, 3)}
<rect x="896" y="292" width="4" height="34" fill="#f0dbe8"/><rect x="926" y="270" width="150" height="1.6" fill="#ffe3cf"/><g fill="#ffe3cf"><rect x="926" y="270" width="1.4" height="13"/><rect x="963" y="270" width="1.4" height="13"/><rect x="1000" y="270" width="1.4" height="13"/><rect x="1037" y="270" width="1.4" height="13"/><rect x="1075" y="270" width="1.4" height="13"/></g></g>
<path d="M850,346 L1118,336 L1150,352 L862,366 Z" fill="#f3d9e6"/><path d="M862,348.500 L1112,339.200 L1134,351 L872,362.500 Z" fill="url(#pool)"/><g class="ripple" fill="#eafffb" opacity=".7"><rect x="900" y="351" width="62" height="1.500" rx=".7"/><rect x="988" y="346" width="78" height="1.500" rx=".7"/><rect x="1040" y="351" width="44" height="1.500" rx=".7"/></g>
<g fill="#ff5f9e"><path d="M884,341 l18,-1 l0,4 l-18,1 Z"/><path d="M910,340 l18,-1 l0,4 l-18,1 Z"/></g>
${palm(846, 338, 150, -22, 0.92, '#2f1450')}${palm(872, 336, 104, 14, 0.66, '#3a1a5c')}
<path d="M812,420 L812,378 Q880,356 960,372 Q1060,390 1200,366 L1200,420 Z" fill="#170b2e"/>
<g fill="#24113f">${[830, 868, 930, 986, 1052, 1110, 1164].map((x, i) => `<ellipse cx="${x}" cy="${380 + (i % 3) * 5}" rx="${30 + (i % 2) * 12}" ry="13"/>`).join('')}</g>
</svg>`;
  }
  root.VCLScene = { draw };
})(self);
